#include "ime_bridge.h"
#include "traditional_chinese.h"

#include "tigirl/Dictionary.h"
#include "tigirl/Engine.h"
#include "tigirl/Lexicon.h"
#include "tigirl/MappedSentenceSupplement.h"
#include "tigirl/SentenceCharacterRanks.h"
#include "tigirl/SentenceDecoder.h"
#include "tigirl/SentenceFivegram.h"
#include "tigirl/SentenceLearning.h"
#include "tigirl/SentenceLearningStore.h"
#include "tigirl/SentenceLexicalPrior.h"
#include "tigirl/SentenceLexicon.h"
#include "tigirl/SentenceSettings.h"
#include "tigirl/UserStore.h"

#include <algorithm>
#include <atomic>
#include <cerrno>
#include <chrono>
#include <condition_variable>
#include <cstring>
#include <fcntl.h>
#include <filesystem>
#include <functional>
#include <map>
#include <memory>
#include <mutex>
#include <optional>
#include <stdexcept>
#include <string_view>
#include <sys/stat.h>
#include <thread>
#include <unistd.h>
#include <zlib.h>

namespace tigerime {
namespace {

struct Session;
void stopDecodeWorker(Session& session);

struct Session {
    std::mutex mutex;
    std::mutex decodeMutex;
    std::condition_variable decodeCv;
    std::thread decodeWorker;
    bool decodeWorkerStop = false;
    bool decodeRunning = false;
    struct DecodeRequest {
        tiger::SentenceDecodeTicket ticket;
        std::shared_ptr<tiger::SentenceDecoder> decoder;
        bool autoCommit = false;
        std::uint64_t sequence = 0;
    };
    std::optional<DecodeRequest> pendingDecode;
    std::optional<tiger::SentenceDecodeTicket> runningTicket;
    std::shared_ptr<std::atomic<bool>> runningCancellation;
    std::uint64_t runningSequence = 0;
    std::uint64_t decodeSequence = 0;
    SentenceDecodeCallback decodeCallback;
    int testDecodeDelayMs = 0;

    std::shared_ptr<const tiger::Dictionary> dictionary;
    std::shared_ptr<const tiger::Lexicon> lexicon;
    std::unique_ptr<tiger::UserStore> userStore;
    std::unique_ptr<tiger::SentenceLearningStore> learningStore;

    std::shared_ptr<const tiger::SentenceLexicon> sentenceLexicon;
    std::shared_ptr<const tiger::SentenceLanguageModel> model;
    std::shared_ptr<const tiger::SentenceLexicalPrior> lexicalPrior;
    std::shared_ptr<const tiger::MappedSentenceSupplement> supplement;

    std::unique_ptr<tiger::Engine> engine;
    std::unique_ptr<tiger::SentenceDecoder> queryDecoder;
    std::shared_ptr<tiger::SentenceDecoder> decoder;
    tiger::SentencePathQueries queries;

    std::uint64_t sentenceResources = 1;
    std::uint64_t decoderResources = 0;
    std::atomic<bool> destroyed{false};
    std::atomic<bool> performanceDiagnostics{false};
    std::atomic<std::uint64_t> performanceRequest{0};
    PerformanceMetrics performance;
    bool autoCommit = true;
    bool selfLearningEnabled = true;
    bool privateInput = false;
    int traditionalMode = kTraditionalModeOff;
    TraditionalConverterCache traditionalCache;

    std::u16string modelError;
    std::u16string sentenceError;

    ~Session() {
        stopDecodeWorker(*this);
    }
};

std::mutex sessionsMutex;
std::map<std::intptr_t, std::shared_ptr<Session>> sessions;
std::intptr_t nextHandle = 1;

using PerfClock = std::chrono::steady_clock;

std::uint64_t elapsedMicros(PerfClock::time_point start) {
    return static_cast<std::uint64_t>(
        std::chrono::duration_cast<std::chrono::microseconds>(PerfClock::now() - start).count());
}

void addMicros(std::uint64_t& target, PerfClock::time_point start) {
    target += elapsedMicros(start);
}

void addMetrics(PerformanceMetrics& target, const PerformanceMetrics& source) {
    target.keyLockWaitMicros += source.keyLockWaitMicros;
    target.keyEngineMicros += source.keyEngineMicros;
    target.keyCommitMicros += source.keyCommitMicros;
    target.keyLearningMicros += source.keyLearningMicros;
    target.decodeSessionLockWaitMicros += source.decodeSessionLockWaitMicros;
    target.decodeLockWaitMicros += source.decodeLockWaitMicros;
    target.decodeRequestMicros += source.decodeRequestMicros;
    target.decodeLearningMicros += source.decodeLearningMicros;
    target.decodeComputeMicros += source.decodeComputeMicros;
    target.decoderLockWaitMicros += source.decoderLockWaitMicros;
    target.decoderTotalMicros += source.decoderTotalMicros;
    target.decodeExpandMicros += source.decodeExpandMicros;
    target.decodeEmitMicros += source.decodeEmitMicros;
    target.decodeApplyMicros += source.decodeApplyMicros;
    target.snapshotEngineMicros += source.snapshotEngineMicros;
    target.snapshotConvertMicros += source.snapshotConvertMicros;
    target.snapshotTraditionalMicros += source.snapshotTraditionalMicros;
    target.snapshotNapiMicros += source.snapshotNapiMicros;
    target.commitTraditionalMicros += source.commitTraditionalMicros;
    target.decodeCount += source.decodeCount;
    target.snapshotCount += source.snapshotCount;
    target.expandedStates += source.expandedStates;
    target.rawLength = source.rawLength != 0 ? source.rawLength : target.rawLength;
    target.candidateCount = source.candidateCount != 0 ? source.candidateCount : target.candidateCount;
    target.allCandidateCount = source.allCandidateCount != 0
        ? source.allCandidateCount : target.allCandidateCount;
    target.traditionalCacheHits += source.traditionalCacheHits;
    target.traditionalCacheMisses += source.traditionalCacheMisses;
}

std::u16string utf8ToUtf16(std::string_view value) {
    std::u16string utf16;
    utf16.reserve(value.size());
    for (std::size_t i = 0; i < value.size();) {
        const auto first = static_cast<unsigned char>(value[i]);
        if (first < 0x80) {
            utf16.push_back(static_cast<char16_t>(first));
            ++i;
            continue;
        }
        std::uint32_t code = 0xfffd;
        std::size_t width = 1;
        if ((first & 0xe0) == 0xc0 && i + 1 < value.size()) {
            code = ((first & 0x1f) << 6) | (static_cast<unsigned char>(value[i + 1]) & 0x3f);
            width = 2;
        } else if ((first & 0xf0) == 0xe0 && i + 2 < value.size()) {
            code = ((first & 0x0f) << 12) |
                ((static_cast<unsigned char>(value[i + 1]) & 0x3f) << 6) |
                (static_cast<unsigned char>(value[i + 2]) & 0x3f);
            width = 3;
        } else if ((first & 0xf8) == 0xf0 && i + 3 < value.size()) {
            code = ((first & 0x07) << 18) |
                ((static_cast<unsigned char>(value[i + 1]) & 0x3f) << 12) |
                ((static_cast<unsigned char>(value[i + 2]) & 0x3f) << 6) |
                (static_cast<unsigned char>(value[i + 3]) & 0x3f);
            width = 4;
        }
        if ((width == 2 && code < 0x80) || (width == 3 && code < 0x800) ||
            (width == 4 && (code < 0x10000 || code > 0x10ffff))) {
            code = 0xfffd;
        }
        i += width;
        if (code <= 0xffff) {
            utf16.push_back(static_cast<char16_t>(code));
        } else {
            code -= 0x10000;
            utf16.push_back(static_cast<char16_t>(0xd800 + (code >> 10)));
            utf16.push_back(static_cast<char16_t>(0xdc00 + (code & 0x3ff)));
        }
    }
    return utf16;
}

std::filesystem::path pathFromUtf8(const std::string& value) {
    return std::filesystem::path(utf8ToUtf16(value));
}

std::filesystem::path sidecarPath(
    const std::filesystem::path& ordinary,
    const std::filesystem::path& suffix) {
    auto path = ordinary;
    path += suffix;
    return path;
}

std::shared_ptr<Session> findSession(std::intptr_t handle) {
    std::lock_guard<std::mutex> lock(sessionsMutex);
    const auto found = sessions.find(handle);
    if (found == sessions.end()) {
        throw std::runtime_error("IME session is not available");
    }
    return found->second;
}

tiger::SentenceDecoderOptions sentenceDecoderOptions() {
    tiger::SentenceDecoderOptions options;
    options.emittedCharacterReward = 2;
    options.wholeInputSingleCharacterReward = 5;
    options.canonicalCodeReward = 0;
    options.canonicalIsolationFactor = 0;
    options.canonicalIsolationMinCodeLength = 4;
    options.lexicalPriorWeight = 0.1;
    options.lexicalCandidateLimit = 5;
    options.autoSelectMinCodeLength = 3;
    options.preserveTruncatedEarlyCommitEvidence = true;
    return options;
}

std::u16string sentenceLearningMode() {
    return u"sentence-v2|tiger-ime|single=1|common=1500";
}

std::shared_ptr<tiger::SentenceDecoder> makeDecoder(
    const std::shared_ptr<const tiger::SentenceLexicon>& lexicon,
    const std::shared_ptr<const tiger::SentenceLanguageModel>& model,
    const std::shared_ptr<const tiger::SentenceLexicalPrior>& lexicalPrior,
    const std::shared_ptr<const tiger::MappedSentenceSupplement>& supplement) {
    if (!lexicon) {
        return {};
    }
    return std::make_shared<tiger::SentenceDecoder>(
        lexicon,
        model,
        sentenceDecoderOptions(),
        supplement,
        lexicalPrior);
}

bool sameTicket(const tiger::SentenceDecodeTicket& left,
    const tiger::SentenceDecodeTicket& right) {
    return left.session == right.session &&
        left.generation == right.generation &&
        left.resources == right.resources &&
        left.raw == right.raw &&
        left.requiredPrefix == right.requiredPrefix &&
        left.lockedPrefix == right.lockedPrefix &&
        left.committedRaw == right.committedRaw;
}

std::shared_ptr<tiger::SentenceDecoder> decoderLocked(Session& session) {
    if (!session.sentenceLexicon) {
        return {};
    }
    if (!session.decoder || session.decoderResources != session.sentenceResources) {
        session.decoder = makeDecoder(
            session.sentenceLexicon,
            session.model,
            session.lexicalPrior,
            session.supplement);
        session.decoderResources = session.sentenceResources;
    }
    return session.decoder;
}

void runDecodeWorker(Session& session);

void startDecodeWorkerLocked(Session& session) {
    if (session.decodeWorker.joinable()) {
        return;
    }
    session.decodeWorkerStop = false;
    session.decodeWorker = std::thread([&session] { runDecodeWorker(session); });
}

void cancelDecodeLocked(Session& session) {
    if (session.runningCancellation) {
        session.runningCancellation->store(true, std::memory_order_release);
    }
    session.pendingDecode.reset();
}

void stopDecodeWorker(Session& session) {
    {
        std::lock_guard<std::mutex> lock(session.mutex);
        session.decodeWorkerStop = true;
        cancelDecodeLocked(session);
        session.decodeCv.notify_all();
    }
    if (session.decodeWorker.joinable() &&
        session.decodeWorker.get_id() != std::this_thread::get_id()) {
        session.decodeWorker.join();
    }
}

void runDecodeWorker(Session& session) {
    for (;;) {
        Session::DecodeRequest request;
        std::shared_ptr<std::atomic<bool>> cancellation;
        int delayMs = 0;
        {
            std::unique_lock<std::mutex> lock(session.mutex);
            session.decodeCv.wait(lock, [&] {
                return session.decodeWorkerStop || session.pendingDecode.has_value();
            });
            if (session.decodeWorkerStop) {
                break;
            }
            request = std::move(*session.pendingDecode);
            session.pendingDecode.reset();
            cancellation = std::make_shared<std::atomic<bool>>(false);
            session.runningCancellation = cancellation;
            session.runningTicket = request.ticket;
            session.runningSequence = request.sequence;
            session.decodeRunning = true;
            delayMs = session.testDecodeDelayMs;
        }

        bool applied = false;
        bool cancelled = false;
        tiger::SentenceDecodeResult result;
        try {
            if (delayMs > 0) {
                std::unique_lock<std::mutex> lock(session.mutex);
                session.decodeCv.wait_for(lock, std::chrono::milliseconds(delayMs), [&] {
                    return session.decodeWorkerStop || cancellation->load(std::memory_order_acquire);
                });
            }
            const bool stopped = session.destroyed.load(std::memory_order_acquire) ||
                cancellation->load(std::memory_order_acquire);
            cancelled = cancelled || stopped;
            if (!stopped && request.decoder) {
                if (session.learningStore) {
                    try {
                        session.learningStore->refresh();
                    } catch (...) {
                    }
                }
                const auto learning = session.learningStore
                    ? session.learningStore->snapshot()
                    : std::shared_ptr<const tiger::SentenceLearningSnapshot>{};
                std::unique_lock<std::mutex> decodeLock(session.decodeMutex);
                if (!session.destroyed.load(std::memory_order_acquire) &&
                    !cancellation->load(std::memory_order_acquire)) {
                    request.decoder->setLearning(learning, sentenceLearningMode());
                    result = request.decoder->decode(
                        request.ticket.raw,
                        20,
                        request.autoCommit,
                        request.ticket.requiredPrefix,
                        request.ticket.lockedPrefix,
                        cancellation);
                    request.decoder->retainCommittedHistory(
                        request.ticket.raw, request.ticket.committedRaw);
                }
                decodeLock.unlock();
                if (!session.destroyed.load(std::memory_order_acquire) &&
                    !cancellation->load(std::memory_order_acquire)) {
                    std::lock_guard<std::mutex> lock(session.mutex);
                    if (session.engine && !session.destroyed.load(std::memory_order_acquire) &&
                        !cancellation->load(std::memory_order_acquire)) {
                        applied = session.engine->applySentenceResult(
                            request.ticket, std::move(result));
                    }
                }
            }
        } catch (const tiger::SentenceDecodeCancelled&) {
            cancelled = true;
        } catch (...) {
            // A failed background decode must leave the synchronous fallback usable.
        }

        SentenceDecodeCallback callback;
        bool stopAfter = false;
        {
            std::lock_guard<std::mutex> lock(session.mutex);
            if (!session.destroyed.load(std::memory_order_acquire) &&
                !cancelled && !cancellation->load(std::memory_order_acquire)) {
                callback = session.decodeCallback;
            }
            if (session.runningCancellation == cancellation) {
                session.runningCancellation.reset();
                session.runningTicket.reset();
                session.runningSequence = 0;
                session.decodeRunning = false;
            }
            stopAfter = session.decodeWorkerStop;
            session.decodeCv.notify_all();
        }
        if (stopAfter) {
            break;
        }
        if (callback) {
            callback(request.sequence, applied);
        }
    }
}

tiger::SentencePathQueries makeQueries(tiger::SentenceDecoder* decoder) {
    tiger::SentencePathQueries queries;
    if (!decoder) {
        return queries;
    }
    queries.complete = [decoder](
        std::u16string_view raw,
        std::u16string_view prefix,
        std::optional<std::u16string_view> excluded,
        bool grouped,
        const tiger::SentenceLockedPrefix* locked) {
        return decoder->hasCompleteCandidate(raw, prefix, excluded, grouped, locked);
    };
    queries.properPrefix = [decoder](std::u16string_view raw) {
        return decoder->isProperCodePrefix(raw);
    };
    queries.competingBoundaryEnd = [decoder](
        std::u16string_view raw, int start, int end, int minimumLength) {
        return decoder->competingBoundaryEnd(raw, start, end, minimumLength);
    };
    return queries;
}

KeyOutcome outcomeFromResult(Session& session, const tiger::KeyResult& result) {
    KeyOutcome output;
    output.handled = result.handled;
    output.cancelComposition = result.cancelComposition;
    output.awaitSentenceDecode = result.awaitSentenceDecode;
    output.openAddWord = result.openAddWord;
    if (!result.commit.empty() && session.traditionalMode != kTraditionalModeOff) {
        const bool trace = session.performanceDiagnostics.load(std::memory_order_relaxed);
        const auto start = trace ? PerfClock::now() : PerfClock::time_point{};
        bool cacheHit = false;
        output.commit = session.traditionalCache.convert(
            result.commit, session.traditionalMode, &cacheHit);
        if (trace) {
            addMicros(session.performance.commitTraditionalMicros, start);
            if (cacheHit) {
                ++session.performance.traditionalCacheHits;
            } else {
                ++session.performance.traditionalCacheMisses;
            }
        }
    } else {
        output.commit = result.commit;
    }
    return output;
}

void commitUserChanges(Session& session) {
    if (!session.engine) {
        return;
    }
    const auto changes = session.engine->takeUserChanges();
    if (changes.empty()) {
        return;
    }
    if (!session.privateInput && session.userStore) {
        try {
            session.lexicon = session.userStore->commit(changes);
            session.engine->setLexicon(session.lexicon);
            return;
        } catch (...) {
            // A failed journal write must not leave unpersisted ranking changes
            // visible. Reload the last durable view before continuing.
        }
    }
    if (session.userStore) {
        try {
            session.lexicon = session.userStore->refresh();
        } catch (...) {
        }
    }
    session.engine->setLexicon(session.lexicon);
}

void commitSentenceLearning(Session& session, const tiger::KeyResult& result) {
    if (result.learning.empty() || !session.learningStore ||
        session.privateInput || !session.selfLearningEnabled) {
        return;
    }
    auto events = result.learning;
    tiger::filterSentenceLearningForMode(events, sentenceLearningMode());
    for (auto& event : events) {
        event.time = tiger::learningNow();
    }
    if (events.empty()) {
        return;
    }
    try {
        session.learningStore->confirm(events);
    } catch (...) {
        // Learning persistence is best-effort; ordinary input stays available.
    }
}

std::shared_ptr<const tiger::SentenceLanguageModel> loadModelFile(
    const std::filesystem::path& path,
    std::u16string& error) {
    error.clear();
    if (path.empty() || !std::filesystem::is_regular_file(path)) {
        error = u"模型文件不存在";
        return {};
    }
    try {
        return tiger::SentenceFivegram::Open(path);
    } catch (const std::exception& exception) {
        error = utf8ToUtf16(exception.what());
        return {};
    } catch (...) {
        error = u"模型文件无效";
        return {};
    }
}

std::shared_ptr<const tiger::SentenceLexicalPrior> loadLexicalPrior(
    const std::filesystem::path& modelPath) {
    if (modelPath.empty()) {
        return {};
    }
    const auto priorPath = modelPath.parent_path() / "sentence-lexical-v1.bin";
    if (!std::filesystem::is_regular_file(priorPath)) {
        return {};
    }
    try {
        return tiger::SentenceLexicalPrior::Open(priorPath);
    } catch (...) {
        return {};
    }
}

void resetDecoder(Session& session) {
    std::lock_guard<std::mutex> lock(session.mutex);
    session.decoder.reset();
    session.decoderResources = 0;
}

void rebuildSentenceResources(Session& session) {
    if (session.engine && session.sentenceLexicon) {
        session.engine->enableSentenceInput(
            true, session.sentenceResources, session.autoCommit, 0);
    }
}

} // namespace

std::intptr_t createSession(
    const std::string& dictionaryPath,
    const std::string& sentenceDictionaryPath,
    const std::string& modelPath,
    const std::string& userJournalPath,
    const std::string& learningJournalPath) {
    if (dictionaryPath.empty()) {
        throw std::runtime_error("Dictionary path is required");
    }
    auto session = std::make_shared<Session>();
    const auto dictionaryFile = pathFromUtf8(dictionaryPath);
    session->dictionary = tiger::Dictionary::Open(dictionaryFile);
    session->lexicon = std::make_shared<tiger::Lexicon>(session->dictionary);

    if (!userJournalPath.empty()) {
        try {
            session->userStore = std::make_unique<tiger::UserStore>(
                session->dictionary, pathFromUtf8(userJournalPath));
            session->lexicon = session->userStore->refresh();
        } catch (...) {
            session->userStore.reset();
            session->lexicon = std::make_shared<tiger::Lexicon>(session->dictionary);
        }
    }

    tiger::SentenceSettings sentenceSettings;
    if (!sentenceDictionaryPath.empty()) {
        try {
            const auto sentencePath = pathFromUtf8(sentenceDictionaryPath);
            auto sentenceDictionary = tiger::Dictionary::Open(sentencePath);
            session->sentenceLexicon = std::make_shared<tiger::SentenceLexicon>(
                sentenceDictionary,
                tiger::sentenceTopCharacters(sentenceSettings.commonCharacterLimit),
                sentenceSettings.whitelist());
            const auto supplementPath = sidecarPath(dictionaryFile, ".supplement.tcd");
            if (std::filesystem::is_regular_file(supplementPath)) {
                try {
                    session->supplement = std::make_shared<tiger::MappedSentenceSupplement>(
                        tiger::Dictionary::Open(supplementPath));
                } catch (...) {
                    session->supplement.reset();
                }
            }
        } catch (const std::exception& exception) {
            session->sentenceError = utf8ToUtf16(exception.what());
            session->sentenceLexicon.reset();
            session->supplement.reset();
        } catch (...) {
            session->sentenceError = u"整句字库加载失败";
            session->sentenceLexicon.reset();
            session->supplement.reset();
        }
    }

    if (!learningJournalPath.empty()) {
        try {
            session->learningStore = std::make_unique<tiger::SentenceLearningStore>(
                pathFromUtf8(learningJournalPath));
            try {
                session->learningStore->refresh();
            } catch (...) {
                // Corrupt learning data must not disable ordinary input.
            }
        } catch (...) {
            session->learningStore.reset();
        }
    }

    if (!modelPath.empty()) {
        const auto path = pathFromUtf8(modelPath);
        session->model = loadModelFile(path, session->modelError);
        if (session->model) {
            session->lexicalPrior = loadLexicalPrior(path);
        }
    }

    session->autoCommit = sentenceSettings.autoCommit;
    session->selfLearningEnabled = sentenceSettings.selfLearning;

    session->engine = std::make_unique<tiger::Engine>(session->lexicon, tiger::Config{});
    if (session->sentenceLexicon) {
        session->engine->enableSentenceInput(
            true,
            session->sentenceResources,
            session->autoCommit,
            sentenceSettings.minimumRetainedRaw);
        session->queryDecoder = std::make_unique<tiger::SentenceDecoder>(
            session->sentenceLexicon,
            nullptr,
            sentenceDecoderOptions(),
            session->supplement,
            session->lexicalPrior);
        session->queries = makeQueries(session->queryDecoder.get());
    }

    std::lock_guard<std::mutex> lock(sessionsMutex);
    const auto handle = nextHandle++;
    sessions.emplace(handle, std::move(session));
    return handle;
}

void destroySession(std::intptr_t handle) {
    std::shared_ptr<Session> session;
    {
        std::lock_guard<std::mutex> lock(sessionsMutex);
        const auto found = sessions.find(handle);
        if (found == sessions.end()) {
            return;
        }
        session = found->second;
        sessions.erase(found);
        session->destroyed.store(true, std::memory_order_release);
    }
    // Cancel and join the session worker before releasing the last owner. The
    // destroyed flag also makes a late synchronous decode harmless.
    stopDecodeWorker(*session);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (session->engine) {
        session->engine->cancel();
    }
}

KeyOutcome processKey(std::intptr_t handle, const KeyInput& input) {
    auto session = findSession(handle);
    const bool trace = session->performanceDiagnostics.load(std::memory_order_relaxed);
    const auto lockStart = trace ? PerfClock::now() : PerfClock::time_point{};
    std::unique_lock<std::mutex> lock(session->mutex);
    if (trace) {
        addMicros(session->performance.keyLockWaitMicros, lockStart);
    }
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    tiger::KeyEvent event;
    event.vk = input.vk;
    event.scan = input.scan;
    event.down = input.down;
    event.shift = input.shift;
    event.ctrl = input.ctrl;
    event.alt = input.alt;
    event.win = input.win;
    event.caps = input.caps;
    event.num = input.num;
    event.extended = input.extended;

    const auto engineStart = trace ? PerfClock::now() : PerfClock::time_point{};
    const auto result = session->engine->process(event, session->queries);
    if (trace) {
        addMicros(session->performance.keyEngineMicros, engineStart);
    }
    const auto commitStart = trace ? PerfClock::now() : PerfClock::time_point{};
    commitUserChanges(*session);
    if (trace) {
        addMicros(session->performance.keyCommitMicros, commitStart);
    }
    const auto learningStart = trace ? PerfClock::now() : PerfClock::time_point{};
    commitSentenceLearning(*session, result);
    if (trace) {
        addMicros(session->performance.keyLearningMicros, learningStart);
    }
    return outcomeFromResult(*session, result);
}

KeyOutcome processLetterGroup(std::intptr_t handle, const std::u16string& letters) {
    auto session = findSession(handle);
    const bool trace = session->performanceDiagnostics.load(std::memory_order_relaxed);
    const auto lockStart = trace ? PerfClock::now() : PerfClock::time_point{};
    std::unique_lock<std::mutex> lock(session->mutex);
    if (trace) {
        addMicros(session->performance.keyLockWaitMicros, lockStart);
    }
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    const auto engineStart = trace ? PerfClock::now() : PerfClock::time_point{};
    const auto result = session->engine->pressLetterGroup(letters, session->queries);
    if (trace) {
        addMicros(session->performance.keyEngineMicros, engineStart);
    }
    const auto commitStart = trace ? PerfClock::now() : PerfClock::time_point{};
    commitUserChanges(*session);
    if (trace) {
        addMicros(session->performance.keyCommitMicros, commitStart);
    }
    const auto learningStart = trace ? PerfClock::now() : PerfClock::time_point{};
    commitSentenceLearning(*session, result);
    if (trace) {
        addMicros(session->performance.keyLearningMicros, learningStart);
    }
    return outcomeFromResult(*session, result);
}

KeyOutcome selectCandidate(std::intptr_t handle, std::uint32_t index) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    const auto selected = session->engine->selectCandidate(index);
    if (!selected) {
        return {};
    }
    commitUserChanges(*session);
    commitSentenceLearning(*session, *selected);
    return outcomeFromResult(*session, *selected);
}

KeyOutcome selectCandidateChecked(
    std::intptr_t handle,
    std::uint32_t index,
    std::uint64_t version,
    const std::u16string& expectedCommit) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    const auto commitMatches = [&](const std::u16string& rawCommit) {
        if (session->traditionalMode == kTraditionalModeOff) {
            return rawCommit == expectedCommit;
        }
        return session->traditionalCache.convert(
            rawCommit, session->traditionalMode) == expectedCommit;
    };
    bool valid = false;
    const auto pageView = session->engine->snapshot(true);
    if (pageView.version == version) {
        std::uint32_t localIndex = index;
        if (pageView.mode == tiger::Mode::Sentence) {
            valid = localIndex < pageView.candidates.size() &&
                commitMatches(pageView.candidates[localIndex].commit);
        } else {
            const auto start = static_cast<std::uint32_t>(pageView.page) *
                static_cast<std::uint32_t>(session->engine->pageSize());
            valid = index >= start;
            localIndex = index - start;
            valid = valid && localIndex < pageView.candidates.size() &&
                commitMatches(pageView.candidates[localIndex].commit);
        }
    } else {
        const auto view = session->engine->snapshot(false);
        valid = view.version == version && index < view.allCandidates.size() &&
            commitMatches(view.allCandidates[index].commit);
    }
    if (!valid) {
        return {};
    }
    const auto selected = session->engine->selectCandidate(index);
    if (!selected) {
        return {};
    }
    commitUserChanges(*session);
    commitSentenceLearning(*session, *selected);
    return outcomeFromResult(*session, *selected);
}

KeyOutcome setChinese(std::intptr_t handle, bool chinese) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    const auto result = session->engine->setChinese(chinese);
    commitUserChanges(*session);
    commitSentenceLearning(*session, result);
    return outcomeFromResult(*session, result);
}

bool setCompositionRaw(std::intptr_t handle, const std::u16string& raw) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    cancelDecodeLocked(*session);
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    return session->engine->setCompositionRaw(raw);
}

bool setCompositionGroups(std::intptr_t handle, const std::vector<std::u16string>& groups) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    cancelDecodeLocked(*session);
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    return session->engine->setCompositionGroups(groups);
}

bool decodeSentence(std::intptr_t handle) {
    auto session = findSession(handle);
    if (session->destroyed.load(std::memory_order_acquire)) {
        return false;
    }
    const bool trace = session->performanceDiagnostics.load(std::memory_order_relaxed);
    PerformanceMetrics delta;
    delta.requestId = session->performanceRequest.load(std::memory_order_relaxed);
    const auto decodeLockStart = trace ? PerfClock::now() : PerfClock::time_point{};
    std::unique_lock<std::mutex> decodeLock(session->decodeMutex);
    if (trace) {
        addMicros(delta.decodeLockWaitMicros, decodeLockStart);
    }

    std::shared_ptr<tiger::SentenceDecoder> decoder;
    tiger::SentenceDecodeTicket ticket;
    bool autoCommit = false;
    {
        const auto sessionLockStart = trace ? PerfClock::now() : PerfClock::time_point{};
        std::unique_lock<std::mutex> lock(session->mutex);
        if (trace) {
            addMicros(delta.decodeSessionLockWaitMicros, sessionLockStart);
        }
        if (session->destroyed.load(std::memory_order_acquire) ||
            !session->engine || !session->sentenceLexicon) {
            return false;
        }
        const auto requestStart = trace ? PerfClock::now() : PerfClock::time_point{};
        const auto request = session->engine->sentenceRequest();
        if (trace) {
            addMicros(delta.decodeRequestMicros, requestStart);
        }
        if (!request) {
            return false;
        }
        ticket = *request;
        autoCommit = session->autoCommit;
        decoder = decoderLocked(*session);
    }
    if (!decoder) {
        return false;
    }

    const auto learningStart = trace ? PerfClock::now() : PerfClock::time_point{};
    if (session->learningStore) {
        try {
            session->learningStore->refresh();
        } catch (...) {
        }
    }
    const auto learning = session->learningStore
        ? session->learningStore->snapshot()
        : std::shared_ptr<const tiger::SentenceLearningSnapshot>{};
    decoder->setLearning(learning, sentenceLearningMode());
    if (trace) {
        addMicros(delta.decodeLearningMicros, learningStart);
    }

    tiger::SentenceDecodeResult result;
    tiger::SentenceDecodeMetrics decoderMetrics;
    const auto decodeStart = trace ? PerfClock::now() : PerfClock::time_point{};
    try {
        result = decoder->decode(
            ticket.raw,
            20,
            autoCommit,
            ticket.requiredPrefix,
            ticket.lockedPrefix,
            {},
            trace ? &decoderMetrics : nullptr);
        decoder->retainCommittedHistory(ticket.raw, ticket.committedRaw);
    } catch (...) {
        return false;
    }
    if (trace) {
        addMicros(delta.decodeComputeMicros, decodeStart);
        delta.decoderLockWaitMicros += decoderMetrics.lockWaitMicros;
        delta.decoderTotalMicros += decoderMetrics.totalMicros;
        delta.decodeExpandMicros += decoderMetrics.expandMicros;
        delta.decodeEmitMicros += decoderMetrics.emitMicros;
        delta.expandedStates += static_cast<std::uint32_t>(
            std::max(0, decoderMetrics.expandedStates));
        ++delta.decodeCount;
        delta.rawLength = static_cast<std::uint32_t>(ticket.raw.size());
        delta.candidateCount = static_cast<std::uint32_t>(result.candidates.size());
    }

    const auto applyStart = trace ? PerfClock::now() : PerfClock::time_point{};
    std::lock_guard<std::mutex> lock(session->mutex);
    if (session->destroyed.load(std::memory_order_acquire) || !session->engine) {
        return false;
    }
    const bool applied = session->engine->applySentenceResult(ticket, std::move(result));
    if (trace) {
        addMicros(delta.decodeApplyMicros, applyStart);
        addMetrics(session->performance, delta);
    }
    return applied;
}

bool sentenceDecodePending(std::intptr_t handle) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    return !session->destroyed.load(std::memory_order_acquire) &&
        session->engine && session->engine->sentenceDecodePending();
}

std::uint64_t requestSentenceDecode(std::intptr_t handle) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (session->destroyed.load(std::memory_order_acquire) ||
        !session->engine || !session->sentenceLexicon ||
        !session->engine->sentenceDecodePending()) {
        return 0;
    }
    const auto request = session->engine->sentenceRequest();
    if (!request) {
        return 0;
    }
    if (session->runningTicket && sameTicket(*session->runningTicket, *request)) {
        return session->runningSequence;
    }
    if (session->pendingDecode && sameTicket(session->pendingDecode->ticket, *request)) {
        return session->pendingDecode->sequence;
    }
    auto decoder = decoderLocked(*session);
    if (!decoder) {
        return 0;
    }
    // A newer key supersedes the running request and replaces any waiting one.
    cancelDecodeLocked(*session);
    const auto sequence = ++session->decodeSequence;
    session->pendingDecode = Session::DecodeRequest{
        *request, std::move(decoder), session->autoCommit, sequence};
    startDecodeWorkerLocked(*session);
    session->decodeCv.notify_all();
    return sequence;
}

void setSentenceDecodeCallback(std::intptr_t handle, SentenceDecodeCallback callback) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    session->decodeCallback = std::move(callback);
}

bool waitSentenceDecode(std::intptr_t handle, std::uint32_t timeoutMs) {
    auto session = findSession(handle);
    std::unique_lock<std::mutex> lock(session->mutex);
    return session->decodeCv.wait_for(lock, std::chrono::milliseconds(timeoutMs), [&] {
        return session->decodeWorkerStop ||
            (!session->decodeRunning && !session->pendingDecode.has_value());
    });
}

bool sentenceDecodeIdle(std::intptr_t handle) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    return !session->decodeRunning && !session->pendingDecode.has_value();
}

void setDecodeDelayForTests(std::intptr_t handle, int milliseconds) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    session->testDecodeDelayMs = std::max(0, milliseconds);
    session->decodeCv.notify_all();
}

SnapshotData snapshot(std::intptr_t handle, bool pageOnly) {
    auto session = findSession(handle);
    const bool trace = session->performanceDiagnostics.load(std::memory_order_relaxed);
    const auto engineStart = trace ? PerfClock::now() : PerfClock::time_point{};
    std::lock_guard<std::mutex> lock(session->mutex);
    if (!session->engine) {
        throw std::runtime_error("IME engine is not initialized");
    }
    auto source = session->engine->snapshot(pageOnly);
    if (trace) {
        addMicros(session->performance.snapshotEngineMicros, engineStart);
    }
    const auto convertStart = trace ? PerfClock::now() : PerfClock::time_point{};
    SnapshotData data;
    data.chinese = source.chinese;
    data.mode = static_cast<int>(source.mode);
    data.raw = std::move(source.raw);
    const auto convertText = [&](const std::u16string& text) {
        if (session->traditionalMode == kTraditionalModeOff || text.empty()) {
            return text;
        }
        const auto traditionalStart = trace ? PerfClock::now() : PerfClock::time_point{};
        bool cacheHit = false;
        std::u16string converted = session->traditionalCache.convert(
            text, session->traditionalMode, &cacheHit);
        if (trace) {
            addMicros(session->performance.snapshotTraditionalMicros, traditionalStart);
            if (cacheHit) {
                ++session->performance.traditionalCacheHits;
            } else {
                ++session->performance.traditionalCacheMisses;
            }
        }
        return converted;
    };
    data.surface = convertText(source.surface);
    data.page = source.page;
    data.total = source.total;
    data.selectedCandidate = source.selectedCandidate;
    data.version = source.version;
    data.sentenceDecodePending = session->engine->sentenceDecodePending();
    data.pageOnly = pageOnly;
    data.compositionGroups = std::move(source.compositionGroups);
    data.candidates.reserve(source.candidates.size());
    for (auto& candidate : source.candidates) {
        std::u16string rawDisplay = std::move(candidate.display);
        std::u16string rawCommit = std::move(candidate.commit);
        std::u16string display = convertText(rawDisplay);
        std::u16string commit = rawCommit == rawDisplay
            ? display : convertText(rawCommit);
        data.candidates.push_back({
            std::move(display),
            std::move(commit),
            std::move(candidate.annotation)});
    }
    if (!pageOnly) {
        data.allCandidates.reserve(source.allCandidates.size());
        for (auto& candidate : source.allCandidates) {
            std::u16string rawDisplay = std::move(candidate.display);
            std::u16string rawCommit = std::move(candidate.commit);
            std::u16string display = convertText(rawDisplay);
            std::u16string commit = rawCommit == rawDisplay
                ? display : convertText(rawCommit);
            data.allCandidates.push_back({
                std::move(display),
                std::move(commit),
                std::move(candidate.annotation)});
        }
    }
    if (trace) {
        addMicros(session->performance.snapshotConvertMicros, convertStart);
        ++session->performance.snapshotCount;
        session->performance.rawLength = static_cast<std::uint32_t>(data.raw.size());
        session->performance.candidateCount = static_cast<std::uint32_t>(data.candidates.size());
        session->performance.allCandidateCount = static_cast<std::uint32_t>(data.allCandidates.size());
    }
    return data;
}

void cancel(std::intptr_t handle) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    cancelDecodeLocked(*session);
    if (session->engine) {
        session->engine->cancel();
    }
    session->decodeCv.notify_all();
}

void focusChanged(std::intptr_t handle) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    cancelDecodeLocked(*session);
    if (session->engine) {
        session->engine->focusChanged();
    }
    session->decodeCv.notify_all();
}

bool loadModel(std::intptr_t handle, const std::string& modelPath, std::u16string& error) {
    auto session = findSession(handle);
    const auto path = pathFromUtf8(modelPath);
    auto model = loadModelFile(path, error);
    if (!model) {
        return false;
    }
    auto prior = loadLexicalPrior(path);
    {
        std::lock_guard<std::mutex> lock(session->mutex);
        session->model = std::move(model);
        session->lexicalPrior = std::move(prior);
        session->modelError.clear();
        ++session->sentenceResources;
        cancelDecodeLocked(*session);
        rebuildSentenceResources(*session);
    }
    resetDecoder(*session);
    return true;
}

void unloadModel(std::intptr_t handle) {
    auto session = findSession(handle);
    {
        std::lock_guard<std::mutex> lock(session->mutex);
        session->model.reset();
        session->lexicalPrior.reset();
        session->modelError.clear();
        ++session->sentenceResources;
        cancelDecodeLocked(*session);
        rebuildSentenceResources(*session);
    }
    resetDecoder(*session);
}

SessionStatus status(std::intptr_t handle) {
    auto session = findSession(handle);
    std::size_t learning = 0;
    if (session->learningStore) {
        try {
            learning = session->learningStore->entries().size();
        } catch (...) {
        }
    }
    std::lock_guard<std::mutex> lock(session->mutex);
    SessionStatus result;
    result.dictionaryLoaded = static_cast<bool>(session->dictionary);
    result.sentenceLoaded = static_cast<bool>(session->sentenceLexicon);
    result.modelLoaded = static_cast<bool>(session->model);
    result.modelBytes = session->model ? session->model->mappedBytes() : 0;
    result.modelError = session->modelError;
    result.sentenceError = session->sentenceError;
    result.learningCount = learning;
    return result;
}

bool configureShortcut(
    std::intptr_t handle,
    int maxCodeLength,
    int pageSize,
    bool shiftToggle,
    bool englishPunctuation,
    bool showComment,
    bool tabClear,
    bool clearOnNoCode,
    bool mixedInput,
    bool autoCommit,
    bool selfLearning,
    bool commonCharsetOnly) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    cancelDecodeLocked(*session);
    if (!session->engine) {
        return false;
    }
    const auto current = session->engine->snapshot();
    tiger::Config config;
    config.defaultChinese = current.chinese;
    config.maxCodeLength = std::clamp(maxCodeLength, 1, 16);
    config.pageSize = std::clamp(pageSize, 1, 10);
    config.shiftToggle = shiftToggle;
    config.englishPunctuation = englishPunctuation;
    config.showComment = showComment;
    // The UI exposes one annotation switch. Schemes without split data emit no split text.
    config.showSplit = showComment;
    config.tabClear = tabClear;
    config.clearOnNoCode = clearOnNoCode;
    config.mixedInput = mixedInput;
    config.commonCharsetOnly = commonCharsetOnly;
    // PC-style paging uses - / =; [ / ] stay available for Chinese brackets.
    config.pageKeys = 0;
    session->autoCommit = autoCommit;
    session->selfLearningEnabled = selfLearning;
    if (session->sentenceLexicon &&
        session->sentenceLexicon->charsetFiltered() != commonCharsetOnly) {
        session->sentenceLexicon = session->sentenceLexicon->filtered(commonCharsetOnly);
        ++session->sentenceResources;
        session->decoder.reset();
        session->decoderResources = 0;
        if (session->queryDecoder) {
            session->queryDecoder = std::make_unique<tiger::SentenceDecoder>(
                session->sentenceLexicon,
                nullptr,
                sentenceDecoderOptions(),
                session->supplement,
                session->lexicalPrior);
            session->queries = makeQueries(session->queryDecoder.get());
        }
    }
    session->engine->refreshConfiguration(config);
    rebuildSentenceResources(*session);
    return true;
}

void setPrivateInput(std::intptr_t handle, bool privateInput) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    session->privateInput = privateInput;
}

bool setTraditionalMode(std::intptr_t handle, int mode) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    const int normalizedMode = normalizeTraditionalMode(mode);
    if (session->traditionalMode == normalizedMode) {
        return true;
    }
    session->traditionalMode = normalizedMode;
    session->traditionalCache.clear();
    return true;
}

std::u16string convertTraditionalText(const std::u16string& text, int mode) {
    return convertTraditional(text, normalizeTraditionalMode(mode));
}

bool clearLearning(std::intptr_t handle) {
    auto session = findSession(handle);
    if (!session->learningStore) {
        return false;
    }
    try {
        session->learningStore->clear();
        return true;
    } catch (...) {
        return false;
    }
}

std::size_t learningCount(std::intptr_t handle) {
    auto session = findSession(handle);
    if (!session->learningStore) {
        return 0;
    }
    try {
        return session->learningStore->entries().size();
    } catch (...) {
        return 0;
    }
}

void setPerformanceDiagnostics(std::intptr_t handle, bool enabled) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    session->performanceDiagnostics.store(enabled, std::memory_order_relaxed);
    if (!enabled) {
        session->performanceRequest.store(0, std::memory_order_relaxed);
        session->performance = {};
    }
}

void beginPerformanceRequest(std::intptr_t handle, std::uint64_t requestId) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (!session->performanceDiagnostics.load(std::memory_order_relaxed)) {
        return;
    }
    session->performanceRequest.store(requestId, std::memory_order_relaxed);
    session->performance = {};
    session->performance.requestId = requestId;
}

void addSnapshotNapiMicros(std::intptr_t handle, std::uint64_t micros) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (session->performanceDiagnostics.load(std::memory_order_relaxed) &&
        session->performanceRequest.load(std::memory_order_relaxed) != 0) {
        session->performance.snapshotNapiMicros += micros;
    }
}

PerformanceMetrics performanceMetrics(std::intptr_t handle, std::uint64_t requestId) {
    auto session = findSession(handle);
    std::lock_guard<std::mutex> lock(session->mutex);
    if (!session->performanceDiagnostics.load(std::memory_order_relaxed) ||
        session->performance.requestId != requestId) {
        return {};
    }
    return session->performance;
}

bool copyRawFile(
    int sourceFd,
    std::uint64_t offset,
    std::uint64_t length,
    const std::string& destination) {
    if (sourceFd < 0) {
        return false;
    }
    const auto target = pathFromUtf8(destination);
    std::error_code error;
    if (target.has_parent_path()) {
        std::filesystem::create_directories(target.parent_path(), error);
    }
    const int output = ::open(target.c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    if (output < 0) {
        return false;
    }
    std::uint64_t copied = 0;
    char buffer[64 * 1024];
    bool ok = true;
    while (copied < length) {
        const auto chunk = static_cast<std::size_t>(
            std::min<std::uint64_t>(sizeof(buffer), length - copied));
        const auto count = ::pread(
            sourceFd, buffer, chunk, static_cast<off_t>(offset + copied));
        if (count <= 0) {
            ok = false;
            break;
        }
        std::size_t written = 0;
        while (written < static_cast<std::size_t>(count)) {
            const auto result = ::write(
                output,
                buffer + written,
                static_cast<std::size_t>(count) - written);
            if (result <= 0) {
                ok = false;
                break;
            }
            written += static_cast<std::size_t>(result);
        }
        if (!ok) {
            break;
        }
        copied += static_cast<std::uint64_t>(count);
    }
    ::close(output);
    return ok && copied == length;
}

std::int64_t gzipRawFileSize(
    int sourceFd,
    std::uint64_t offset,
    std::uint64_t length) {
    if (sourceFd < 0 || length < 18) {
        return -1;
    }
    std::uint8_t header[2];
    if (::pread(sourceFd, header, sizeof(header), static_cast<off_t>(offset)) !=
        static_cast<ssize_t>(sizeof(header))) {
        return -1;
    }
    if (header[0] != 0x1f || header[1] != 0x8b) {
        return -1;
    }
    std::uint8_t trailer[4];
    if (::pread(
            sourceFd,
            trailer,
            sizeof(trailer),
            static_cast<off_t>(offset + length - sizeof(trailer))) !=
        static_cast<ssize_t>(sizeof(trailer))) {
        return -1;
    }
    const auto size = static_cast<std::uint64_t>(trailer[0]) |
        (static_cast<std::uint64_t>(trailer[1]) << 8) |
        (static_cast<std::uint64_t>(trailer[2]) << 16) |
        (static_cast<std::uint64_t>(trailer[3]) << 24);
    return static_cast<std::int64_t>(size);
}

std::int64_t inflateRawFile(
    int sourceFd,
    std::uint64_t offset,
    std::uint64_t length,
    const std::string& destination) {
    if (sourceFd < 0 || length == 0) {
        return -1;
    }
    const auto target = pathFromUtf8(destination);
    std::error_code error;
    if (target.has_parent_path()) {
        std::filesystem::create_directories(target.parent_path(), error);
    }
    const int output = ::open(target.c_str(), O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0600);
    if (output < 0) {
        return -1;
    }

    z_stream stream{};
    if (inflateInit2(&stream, 15 + 16) != Z_OK) {
        ::close(output);
        return -1;
    }

    char input[64 * 1024];
    char buffer[64 * 1024];
    std::uint64_t consumed = 0;
    std::int64_t written = 0;
    int status = Z_OK;
    bool ok = true;
    while (status != Z_STREAM_END) {
        if (stream.avail_in == 0) {
            if (consumed >= length) {
                ok = false;
                break;
            }
            const auto chunk = static_cast<std::size_t>(
                std::min<std::uint64_t>(sizeof(input), length - consumed));
            const auto count = ::pread(
                sourceFd, input, chunk, static_cast<off_t>(offset + consumed));
            if (count <= 0) {
                ok = false;
                break;
            }
            consumed += static_cast<std::uint64_t>(count);
            stream.next_in = reinterpret_cast<Bytef*>(input);
            stream.avail_in = static_cast<uInt>(count);
        }
        stream.next_out = reinterpret_cast<Bytef*>(buffer);
        stream.avail_out = static_cast<uInt>(sizeof(buffer));
        status = inflate(&stream, Z_NO_FLUSH);
        if (status != Z_OK && status != Z_STREAM_END) {
            ok = false;
            break;
        }
        const auto produced = sizeof(buffer) - stream.avail_out;
        std::size_t done = 0;
        while (done < produced) {
            const auto result = ::write(output, buffer + done, produced - done);
            if (result <= 0) {
                ok = false;
                break;
            }
            done += static_cast<std::size_t>(result);
        }
        if (!ok) {
            break;
        }
        written += static_cast<std::int64_t>(produced);
    }
    inflateEnd(&stream);
    ::close(output);
    if (!ok || status != Z_STREAM_END) {
        std::filesystem::remove(target, error);
        return -1;
    }
    return written;
}

} // namespace tigerime
