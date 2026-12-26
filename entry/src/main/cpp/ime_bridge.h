#pragma once

#include "tigirl/SentenceSettings.h"
#include <cstdint>
#include <cstddef>
#include <functional>
#include <string>
#include <vector>

namespace tigerime {

struct KeyInput {
    int vk = 0;
    int scan = 0;
    bool down = true;
    bool shift = false;
    bool ctrl = false;
    bool alt = false;
    bool win = false;
    bool caps = false;
    bool num = true;
    bool extended = false;
};

struct KeyOutcome {
    bool handled = false;
    bool cancelComposition = false;
    bool awaitSentenceDecode = false;
    bool openAddWord = false;
    std::u16string commit;
};

struct CandidateData {
    std::u16string display;
    std::u16string commit;
    std::u16string annotation;
};

struct SnapshotData {
    bool chinese = true;
    int mode = 0;
    std::u16string raw;
    std::u16string surface;
    int page = 0;
    std::uint32_t total = 0;
    int selectedCandidate = -1;
    std::uint64_t version = 0;
    bool sentenceDecodePending = false;
    bool pageOnly = false;
    std::vector<std::u16string> compositionGroups;
    std::vector<CandidateData> candidates;
    std::vector<CandidateData> allCandidates;
};

struct SessionStatus {
    bool dictionaryLoaded = false;
    bool sentenceLoaded = false;
    bool modelLoaded = false;
    std::uint64_t modelBytes = 0;
    std::u16string modelError;
    std::u16string sentenceError;
    std::size_t learningCount = 0;
};

struct PerformanceMetrics {
    std::uint64_t requestId = 0;
    std::uint64_t keyLockWaitMicros = 0;
    std::uint64_t keyEngineMicros = 0;
    std::uint64_t keyCommitMicros = 0;
    std::uint64_t keyLearningMicros = 0;
    std::uint64_t decodeSessionLockWaitMicros = 0;
    std::uint64_t decodeLockWaitMicros = 0;
    std::uint64_t decodeRequestMicros = 0;
    std::uint64_t decodeLearningMicros = 0;
    std::uint64_t decodeComputeMicros = 0;
    std::uint64_t decoderLockWaitMicros = 0;
    std::uint64_t decoderTotalMicros = 0;
    std::uint64_t decodeExpandMicros = 0;
    std::uint64_t decodeEmitMicros = 0;
    std::uint64_t decodeApplyMicros = 0;
    std::uint64_t snapshotEngineMicros = 0;
    std::uint64_t snapshotConvertMicros = 0;
    std::uint64_t snapshotTraditionalMicros = 0;
    std::uint64_t snapshotNapiMicros = 0;
    std::uint64_t commitTraditionalMicros = 0;
    std::uint32_t decodeCount = 0;
    std::uint32_t snapshotCount = 0;
    std::uint32_t expandedStates = 0;
    std::uint32_t rawLength = 0;
    std::uint32_t candidateCount = 0;
    std::uint32_t allCandidateCount = 0;
    std::uint32_t traditionalCacheHits = 0;
    std::uint32_t traditionalCacheMisses = 0;
};

std::intptr_t createSession(
    const std::string& dictionaryPath,
    const std::string& sentenceDictionaryPath,
    const std::string& modelPath,
    const std::string& userJournalPath,
    const std::string& learningJournalPath);
void destroySession(std::intptr_t handle);

KeyOutcome processKey(std::intptr_t handle, const KeyInput& input);
KeyOutcome processLetterGroup(std::intptr_t handle, const std::u16string& letters);
KeyOutcome selectCandidate(std::intptr_t handle, std::uint32_t index);
// Select only when the displayed candidate version and commit text still match.
KeyOutcome selectCandidateChecked(
    std::intptr_t handle,
    std::uint32_t index,
    std::uint64_t version,
    const std::u16string& expectedCommit);
KeyOutcome setChinese(std::intptr_t handle, bool chinese);
bool setCompositionRaw(std::intptr_t handle, const std::u16string& raw, int editStart=-1);
bool setCompositionGroups(std::intptr_t handle, const std::vector<std::u16string>& groups, int editStart=-1);
std::string takeSentenceTrace(std::intptr_t handle, std::uint64_t sequence);
std::u16string takeSentenceAutoCommit(std::intptr_t handle, std::uint64_t sequence, int liveCursor=-1);
bool decodeSentence(std::intptr_t handle);
bool sentenceDecodePending(std::intptr_t handle);
// Queue the latest background decode. No more than one request is retained
// while another request is running.
// Returns the queued request sequence, or zero when no decode is pending.
std::uint64_t requestSentenceDecode(std::intptr_t handle);
bool waitSentenceDecode(std::intptr_t handle, std::uint32_t timeoutMs);
bool sentenceDecodeIdle(std::intptr_t handle);
using SentenceDecodeCallback = std::function<void(std::uint64_t sequence, bool applied)>;
void setSentenceDecodeCallback(std::intptr_t handle, SentenceDecodeCallback callback);
// Host-test hook for deterministic cancellation/ordering tests.
void setDecodeDelayForTests(std::intptr_t handle, int milliseconds);
// When pageOnly is true, only the current page is transferred and
// allCandidates stays empty.
SnapshotData snapshot(std::intptr_t handle, bool pageOnly = false);
void cancel(std::intptr_t handle);
void focusChanged(std::intptr_t handle);

bool loadModel(std::intptr_t handle, const std::string& modelPath, std::u16string& error);
void unloadModel(std::intptr_t handle);
SessionStatus status(std::intptr_t handle);

bool copyRawFile(int sourceFd, std::uint64_t offset, std::uint64_t length, const std::string& destination);

std::int64_t gzipRawFileSize(int sourceFd, std::uint64_t offset, std::uint64_t length);

std::string rawFileSha256(int sourceFd, std::uint64_t offset, std::uint64_t length);

std::int64_t inflateRawFile(
    int sourceFd,
    std::uint64_t offset,
    std::uint64_t length,
    const std::string& destination);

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
    bool commonCharsetOnly,
    const tiger::SentenceSettings& sentence = {});

void setPrivateInput(std::intptr_t handle, bool privateInput);
bool setTraditionalMode(std::intptr_t handle, int mode);
std::u16string convertTraditionalText(const std::u16string& text, int mode);
bool clearLearning(std::intptr_t handle);
std::size_t learningCount(std::intptr_t handle);

void setPerformanceDiagnostics(std::intptr_t handle, bool enabled);
void beginPerformanceRequest(std::intptr_t handle, std::uint64_t requestId);
void addSnapshotNapiMicros(std::intptr_t handle, std::uint64_t micros);
PerformanceMetrics performanceMetrics(std::intptr_t handle, std::uint64_t requestId);

}
