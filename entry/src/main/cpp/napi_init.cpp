#include "napi/native_api.h"
#include "ime_bridge.h"

#include <algorithm>
#include <array>
#include <atomic>
#include <chrono>
#include <cstdint>
#include <map>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace {

using namespace tigerime;

void throwError(napi_env env, const std::string& message) {
    napi_throw_error(env, nullptr, message.c_str());
}

std::string stringFromValue(napi_env env, napi_value value, const char* name) {
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type != napi_string) {
        throw std::runtime_error(std::string(name) + " must be a string");
    }
    std::size_t length = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok) {
        throw std::runtime_error(std::string("cannot read ") + name);
    }
    std::string result(length, '\0');
    std::size_t copied = 0;
    if (length > 0 &&
        napi_get_value_string_utf8(env, value, result.data(), result.size() + 1, &copied) != napi_ok) {
        throw std::runtime_error(std::string("cannot decode ") + name);
    }
    result.resize(copied);
    return result;
}

std::u16string string16FromValue(napi_env env, napi_value value, const char* name) {
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type != napi_string) {
        throw std::runtime_error(std::string(name) + " must be a string");
    }
    std::size_t length = 0;
    if (napi_get_value_string_utf16(env, value, nullptr, 0, &length) != napi_ok) {
        throw std::runtime_error(std::string("cannot read ") + name);
    }
    std::u16string result(length + 1, u'\0');
    std::size_t copied = 0;
    if (length > 0 &&
        napi_get_value_string_utf16(env, value, result.data(), result.size(), &copied) != napi_ok) {
        throw std::runtime_error(std::string("cannot decode ") + name);
    }
    result.resize(copied);
    return result;
}

bool hasProperty(napi_env env, napi_value object, const char* name) {
    bool present = false;
    if (napi_has_named_property(env, object, name, &present) != napi_ok) {
        throw std::runtime_error(std::string("cannot inspect property ") + name);
    }
    return present;
}

napi_value property(napi_env env, napi_value object, const char* name) {
    napi_value value = nullptr;
    if (napi_get_named_property(env, object, name, &value) != napi_ok) {
        throw std::runtime_error(std::string("cannot read property ") + name);
    }
    return value;
}

bool boolProperty(napi_env env, napi_value object, const char* name, bool fallback) {
    if (!hasProperty(env, object, name)) {
        return fallback;
    }
    napi_value value = property(env, object, name);
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type == napi_undefined || type == napi_null) {
        return fallback;
    }
    bool result = false;
    if (type != napi_boolean || napi_get_value_bool(env, value, &result) != napi_ok) {
        throw std::runtime_error(std::string(name) + " must be a boolean");
    }
    return result;
}

int intProperty(napi_env env, napi_value object, const char* name, int fallback) {
    if (!hasProperty(env, object, name)) {
        return fallback;
    }
    napi_value value = property(env, object, name);
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type == napi_undefined || type == napi_null) {
        return fallback;
    }
    std::int32_t result = 0;
    if (type != napi_number || napi_get_value_int32(env, value, &result) != napi_ok) {
        throw std::runtime_error(std::string(name) + " must be an integer");
    }
    return result;
}

std::uint32_t uintProperty(napi_env env, napi_value object, const char* name, std::uint32_t fallback) {
    if (!hasProperty(env, object, name)) {
        return fallback;
    }
    napi_value value = property(env, object, name);
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type == napi_undefined || type == napi_null) {
        return fallback;
    }
    std::uint32_t result = 0;
    if (type != napi_number || napi_get_value_uint32(env, value, &result) != napi_ok) {
        throw std::runtime_error(std::string(name) + " must be an unsigned integer");
    }
    return result;
}

std::int64_t int64Value(napi_env env, napi_value value, const char* name) {
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type != napi_number) {
        throw std::runtime_error(std::string(name) + " must be a number");
    }
    std::int64_t result = 0;
    if (napi_get_value_int64(env, value, &result) != napi_ok) {
        throw std::runtime_error(std::string("cannot read ") + name);
    }
    return result;
}

std::uint32_t uint32Value(napi_env env, napi_value value, const char* name) {
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, value, &type) != napi_ok || type != napi_number) {
        throw std::runtime_error(std::string(name) + " must be a number");
    }
    std::uint32_t result = 0;
    if (napi_get_value_uint32(env, value, &result) != napi_ok) {
        throw std::runtime_error(std::string("cannot read ") + name);
    }
    return result;
}

bool boolValue(napi_env env, napi_value value) {
    bool result = false;
    if (napi_get_value_bool(env, value, &result) != napi_ok) {
        throw std::runtime_error("expected a boolean");
    }
    return result;
}

napi_value utf16String(napi_env env, const std::u16string& text) {
    napi_value result = nullptr;
    if (napi_create_string_utf16(
            env,
            reinterpret_cast<const char16_t*>(text.data()),
            text.size(),
            &result) != napi_ok) {
        throw std::runtime_error("cannot create UTF-16 string");
    }
    return result;
}

void setBool(napi_env env, napi_value object, const char* name, bool value) {
    napi_value item = nullptr;
    napi_get_boolean(env, value, &item);
    napi_set_named_property(env, object, name, item);
}

void setString(napi_env env, napi_value object, const char* name, const std::u16string& value) {
    napi_set_named_property(env, object, name, utf16String(env, value));
}

void setInt(napi_env env, napi_value object, const char* name, std::int32_t value) {
    napi_value item = nullptr;
    napi_create_int32(env, value, &item);
    napi_set_named_property(env, object, name, item);
}

void setUint(napi_env env, napi_value object, const char* name, std::uint32_t value) {
    napi_value item = nullptr;
    napi_create_uint32(env, value, &item);
    napi_set_named_property(env, object, name, item);
}

void setDouble(napi_env env, napi_value object, const char* name, double value) {
    napi_value item = nullptr;
    napi_create_double(env, value, &item);
    napi_set_named_property(env, object, name, item);
}

napi_value getArg(napi_env env, napi_callback_info info, std::size_t index, std::size_t expected) {
    std::size_t argc = expected;
    std::vector<napi_value> args(expected);
    if (napi_get_cb_info(env, info, &argc, args.data(), nullptr, nullptr) != napi_ok) {
        throw std::runtime_error("cannot read native arguments");
    }
    if (argc <= index) {
        throw std::runtime_error("missing native argument");
    }
    return args[index];
}

std::array<napi_value, 5> getArgs(napi_env env, napi_callback_info info, std::size_t expected) {
    std::array<napi_value, 5> args{};
    std::size_t argc = expected;
    if (napi_get_cb_info(env, info, &argc, args.data(), nullptr, nullptr) != napi_ok) {
        throw std::runtime_error("cannot read native arguments");
    }
    if (argc < expected) {
        throw std::runtime_error("missing native argument");
    }
    return args;
}

bool optionalBoolArg(napi_env env, napi_callback_info info, std::size_t index, bool fallback) {
    std::array<napi_value, 5> args{};
    std::size_t argc = index + 1;
    if (napi_get_cb_info(env, info, &argc, args.data(), nullptr, nullptr) != napi_ok) {
        throw std::runtime_error("cannot read native arguments");
    }
    if (argc <= index) {
        return fallback;
    }
    napi_valuetype type = napi_undefined;
    if (napi_typeof(env, args[index], &type) != napi_ok) {
        throw std::runtime_error("cannot inspect native argument");
    }
    if (type == napi_undefined || type == napi_null) {
        return fallback;
    }
    if (type != napi_boolean) {
        throw std::runtime_error("pageOnly must be a boolean");
    }
    return boolValue(env, args[index]);
}

std::intptr_t handleValue(napi_env env, napi_value value) {
    return static_cast<std::intptr_t>(int64Value(env, value, "engine handle"));
}

napi_value makeOutcome(napi_env env, const KeyOutcome& outcome) {
    napi_value object = nullptr;
    napi_create_object(env, &object);
    setBool(env, object, "handled", outcome.handled);
    setBool(env, object, "cancelComposition", outcome.cancelComposition);
    setBool(env, object, "awaitSentenceDecode", outcome.awaitSentenceDecode);
    setBool(env, object, "openAddWord", outcome.openAddWord);
    setString(env, object, "commit", outcome.commit);
    return object;
}

KeyInput parseKeyInput(napi_env env, napi_value value) {
    KeyInput input;
    input.vk = intProperty(env, value, "vk", 0);
    input.scan = intProperty(env, value, "scan", 0);
    input.down = boolProperty(env, value, "down", true);
    input.shift = boolProperty(env, value, "shift", false);
    input.ctrl = boolProperty(env, value, "ctrl", false);
    input.alt = boolProperty(env, value, "alt", false);
    input.win = boolProperty(env, value, "win", false);
    input.caps = boolProperty(env, value, "caps", false);
    input.num = boolProperty(env, value, "num", true);
    input.extended = boolProperty(env, value, "extended", false);
    return input;
}

napi_value makeSnapshot(napi_env env, const SnapshotData& data) {
    napi_value object = nullptr;
    napi_create_object(env, &object);
    setBool(env, object, "chinese", data.chinese);
    setInt(env, object, "mode", data.mode);
    setString(env, object, "raw", data.raw);
    setString(env, object, "surface", data.surface);
    setInt(env, object, "page", data.page);
    setUint(env, object, "total", data.total);
    setInt(env, object, "selectedCandidate", data.selectedCandidate);
    setDouble(env, object, "version", static_cast<double>(data.version));
    setBool(env, object, "sentenceDecodePending", data.sentenceDecodePending);

    napi_value groups = nullptr;
    napi_create_array_with_length(env, data.compositionGroups.size(), &groups);
    for (std::uint32_t i = 0; i < data.compositionGroups.size(); ++i) {
        napi_set_element(env, groups, i, utf16String(env, data.compositionGroups[i]));
    }
    napi_set_named_property(env, object, "compositionGroups", groups);

    napi_value displayKey = nullptr;
    napi_value commitKey = nullptr;
    napi_value annotationKey = nullptr;
    napi_create_string_utf8(env, "display", NAPI_AUTO_LENGTH, &displayKey);
    napi_create_string_utf8(env, "commit", NAPI_AUTO_LENGTH, &commitKey);
    napi_create_string_utf8(env, "annotation", NAPI_AUTO_LENGTH, &annotationKey);
    const napi_value emptyString = utf16String(env, std::u16string{});
    auto makeCandidateItem = [&](const CandidateData& candidate) {
        napi_value item = nullptr;
        napi_create_object(env, &item);
        napi_value display = utf16String(env, candidate.display);
        napi_set_property(env, item, displayKey, display);
        if (candidate.commit == candidate.display) {
            napi_set_property(env, item, commitKey, display);
        } else {
            napi_set_property(env, item, commitKey, utf16String(env, candidate.commit));
        }
        napi_set_property(env, item, annotationKey,
            candidate.annotation.empty() ? emptyString : utf16String(env, candidate.annotation));
        return item;
    };
    auto makeCandidates = [&](const std::vector<CandidateData>& source) {
        napi_value candidates = nullptr;
        napi_create_array_with_length(env, source.size(), &candidates);
        for (std::uint32_t i = 0; i < source.size(); ++i) {
            napi_set_element(env, candidates, i, makeCandidateItem(source[i]));
        }
        return candidates;
    };
    if (data.pageOnly) {
        napi_value pageCandidates = makeCandidates(data.candidates);
        napi_set_named_property(env, object, "allCandidates", pageCandidates);
        napi_set_named_property(env, object, "candidates", pageCandidates);
        return object;
    }
    const bool pagePrefix = data.page == 0 && data.candidates.size() < data.allCandidates.size();
    const bool sharedPage = data.page == 0 && data.candidates.size() == data.allCandidates.size();
    napi_value candidates = nullptr;
    if (pagePrefix) {
        napi_create_array_with_length(env, data.candidates.size(), &candidates);
    }
    napi_value allCandidates = nullptr;
    napi_create_array_with_length(env, data.allCandidates.size(), &allCandidates);
    for (std::uint32_t i = 0; i < data.allCandidates.size(); ++i) {
        napi_value item = makeCandidateItem(data.allCandidates[i]);
        napi_set_element(env, allCandidates, i, item);
        if (pagePrefix && i < data.candidates.size()) {
            napi_set_element(env, candidates, i, item);
        }
    }
    napi_set_named_property(env, object, "allCandidates", allCandidates);
    if (sharedPage) {
        candidates = allCandidates;
    } else if (!pagePrefix) {
        candidates = makeCandidates(data.candidates);
    }
    napi_set_named_property(env, object, "candidates", candidates);
    return object;
}

napi_value makeStatus(napi_env env, const SessionStatus& status) {
    napi_value object = nullptr;
    napi_create_object(env, &object);
    setBool(env, object, "dictionaryLoaded", status.dictionaryLoaded);
    setBool(env, object, "sentenceLoaded", status.sentenceLoaded);
    setBool(env, object, "modelLoaded", status.modelLoaded);
    setDouble(env, object, "modelBytes", static_cast<double>(status.modelBytes));
    setString(env, object, "modelError", status.modelError);
    setString(env, object, "sentenceError", status.sentenceError);
    setDouble(env, object, "learningCount", static_cast<double>(status.learningCount));
    return object;
}

napi_value makePerformanceMetrics(napi_env env, const PerformanceMetrics& metrics) {
    napi_value object = nullptr;
    napi_create_object(env, &object);
    setDouble(env, object, "requestId", static_cast<double>(metrics.requestId));
    setDouble(env, object, "keyLockWaitMicros",
        static_cast<double>(metrics.keyLockWaitMicros));
    setDouble(env, object, "keyEngineMicros",
        static_cast<double>(metrics.keyEngineMicros));
    setDouble(env, object, "keyCommitMicros",
        static_cast<double>(metrics.keyCommitMicros));
    setDouble(env, object, "keyLearningMicros",
        static_cast<double>(metrics.keyLearningMicros));
    setDouble(env, object, "decodeSessionLockWaitMicros",
        static_cast<double>(metrics.decodeSessionLockWaitMicros));
    setDouble(env, object, "decodeLockWaitMicros",
        static_cast<double>(metrics.decodeLockWaitMicros));
    setDouble(env, object, "decodeRequestMicros",
        static_cast<double>(metrics.decodeRequestMicros));
    setDouble(env, object, "decodeLearningMicros",
        static_cast<double>(metrics.decodeLearningMicros));
    setDouble(env, object, "decodeComputeMicros",
        static_cast<double>(metrics.decodeComputeMicros));
    setDouble(env, object, "decoderLockWaitMicros",
        static_cast<double>(metrics.decoderLockWaitMicros));
    setDouble(env, object, "decoderTotalMicros",
        static_cast<double>(metrics.decoderTotalMicros));
    setDouble(env, object, "decodeExpandMicros",
        static_cast<double>(metrics.decodeExpandMicros));
    setDouble(env, object, "decodeEmitMicros",
        static_cast<double>(metrics.decodeEmitMicros));
    setDouble(env, object, "decodeApplyMicros",
        static_cast<double>(metrics.decodeApplyMicros));
    setDouble(env, object, "snapshotEngineMicros",
        static_cast<double>(metrics.snapshotEngineMicros));
    setDouble(env, object, "snapshotConvertMicros",
        static_cast<double>(metrics.snapshotConvertMicros));
    setDouble(env, object, "snapshotTraditionalMicros",
        static_cast<double>(metrics.snapshotTraditionalMicros));
    setDouble(env, object, "snapshotNapiMicros",
        static_cast<double>(metrics.snapshotNapiMicros));
    setDouble(env, object, "commitTraditionalMicros",
        static_cast<double>(metrics.commitTraditionalMicros));
    setUint(env, object, "decodeCount", metrics.decodeCount);
    setUint(env, object, "snapshotCount", metrics.snapshotCount);
    setUint(env, object, "expandedStates", metrics.expandedStates);
    setUint(env, object, "rawLength", metrics.rawLength);
    setUint(env, object, "candidateCount", metrics.candidateCount);
    setUint(env, object, "allCandidateCount", metrics.allCandidateCount);
    setUint(env, object, "traditionalCacheHits", metrics.traditionalCacheHits);
    setUint(env, object, "traditionalCacheMisses", metrics.traditionalCacheMisses);
    return object;
}

struct DecodeListener {
    napi_env env = nullptr;
    napi_threadsafe_function tsfn = nullptr;
    std::intptr_t handle = 0;
    std::atomic<bool> active{true};
};

struct DecodeCompletion {
    std::shared_ptr<DecodeListener> listener;
    std::uint64_t sequence = 0;
    bool applied = false;
};

std::mutex decodeListenersMutex;
std::map<std::pair<napi_env, std::intptr_t>, std::shared_ptr<DecodeListener>> decodeListeners;

void callDecodeListener(
    napi_env env,
    napi_value callback,
    void*,
    void* data) {
    std::unique_ptr<DecodeCompletion> completion(
        static_cast<DecodeCompletion*>(data));
    if (!completion || !completion->listener ||
        !completion->listener->active.load(std::memory_order_acquire) || !callback) {
        return;
    }
    napi_value undefined = nullptr;
    napi_get_undefined(env, &undefined);
    napi_value argv[2] = {nullptr, nullptr};
    napi_create_int64(env, static_cast<std::int64_t>(completion->sequence), &argv[0]);
    napi_get_boolean(env, completion->applied, &argv[1]);
    napi_value result = nullptr;
    napi_call_function(env, undefined, callback, 2, argv, &result);
}

void removeDecodeListener(napi_env env, std::intptr_t handle) {
    std::shared_ptr<DecodeListener> listener;
    {
        std::lock_guard<std::mutex> lock(decodeListenersMutex);
        const auto found = decodeListeners.find({env, handle});
        if (found == decodeListeners.end()) {
            return;
        }
        listener = std::move(found->second);
        decodeListeners.erase(found);
    }
    listener->active.store(false, std::memory_order_release);
    try {
        setSentenceDecodeCallback(handle, {});
    } catch (...) {
    }
    if (listener->tsfn) {
        napi_release_threadsafe_function(listener->tsfn, napi_tsfn_release);
    }
}

template <typename Fn>
napi_value guard(napi_env env, Fn&& fn) {
    try {
        return fn();
    } catch (const std::exception& exception) {
        throwError(env, exception.what());
    } catch (...) {
        throwError(env, "unknown native error");
    }
    return nullptr;
}

napi_value GetVersion(napi_env env, napi_callback_info) {
    return guard(env, [&]() {
        napi_value version = nullptr;
        napi_create_string_utf8(env, "0.1.0", NAPI_AUTO_LENGTH, &version);
        return version;
    });
}

napi_value CreateEngine(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 5);
        const auto handle = createSession(
            stringFromValue(env, args[0], "dictionaryPath"),
            stringFromValue(env, args[1], "sentenceDictionaryPath"),
            stringFromValue(env, args[2], "modelPath"),
            stringFromValue(env, args[3], "userJournalPath"),
            stringFromValue(env, args[4], "learningJournalPath"));
        napi_value result = nullptr;
        napi_create_int64(env, static_cast<std::int64_t>(handle), &result);
        return result;
    });
}

napi_value DestroyEngine(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        const auto handle = handleValue(env, args[0]);
        removeDecodeListener(env, handle);
        destroySession(handle);
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value ProcessKey(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto outcome = processKey(handleValue(env, args[0]), parseKeyInput(env, args[1]));
        return makeOutcome(env, outcome);
    });
}

napi_value ProcessLetterGroup(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto outcome = processLetterGroup(
            handleValue(env, args[0]), string16FromValue(env, args[1], "letters"));
        return makeOutcome(env, outcome);
    });
}

napi_value SelectCandidate(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto outcome = selectCandidate(
            handleValue(env, args[0]), uint32Value(env, args[1], "candidate index"));
        return makeOutcome(env, outcome);
    });
}

napi_value SelectCandidateChecked(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 4);
        const auto outcome = selectCandidateChecked(
            handleValue(env, args[0]),
            uint32Value(env, args[1], "candidate index"),
            static_cast<std::uint64_t>(int64Value(env, args[2], "candidate version")),
            string16FromValue(env, args[3], "candidate commit"));
        return makeOutcome(env, outcome);
    });
}

napi_value SetChinese(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto outcome = setChinese(handleValue(env, args[0]), boolValue(env, args[1]));
        return makeOutcome(env, outcome);
    });
}

// Optional third argument preserves whole-composition replacement for older callers.
int optionalCompositionOffset(napi_env env, napi_callback_info info) {
    std::array<napi_value,3> args{};
    std::size_t count=args.size();
    if(napi_get_cb_info(env,info,&count,args.data(),nullptr,nullptr)!=napi_ok)
        throw std::runtime_error("cannot read composition offset");
    if(count<3)return -1;
    napi_valuetype type=napi_undefined;
    if(napi_typeof(env,args[2],&type)==napi_ok && type==napi_undefined)return -1;
    const auto offset=int64Value(env,args[2],"composition offset");
    if(offset<0 || offset>2147483647)throw std::runtime_error("invalid composition offset");
    return static_cast<int>(offset);
}

napi_value SetCompositionRaw(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        napi_value result = nullptr;
        napi_get_boolean(env,
            setCompositionRaw(handleValue(env, args[0]), string16FromValue(env, args[1], "raw"), optionalCompositionOffset(env, info)),
            &result);
        return result;
    });
}

napi_value SetCompositionGroups(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        napi_valuetype type = napi_undefined;
        if (napi_typeof(env, args[1], &type) != napi_ok || type != napi_object) {
            throw std::runtime_error("groups must be an array");
        }
        bool array = false;
        if (napi_is_array(env, args[1], &array) != napi_ok || !array) {
            throw std::runtime_error("groups must be an array");
        }
        std::uint32_t count = 0;
        if (napi_get_array_length(env, args[1], &count) != napi_ok) {
            throw std::runtime_error("cannot read group count");
        }
        std::vector<std::u16string> groups;
        groups.reserve(count);
        for (std::uint32_t index = 0; index < count; ++index) {
            napi_value item = nullptr;
            if (napi_get_element(env, args[1], index, &item) != napi_ok) {
                throw std::runtime_error("cannot read group");
            }
            groups.push_back(string16FromValue(env, item, "group"));
        }
        napi_value result = nullptr;
        napi_get_boolean(env, setCompositionGroups(handleValue(env, args[0]), groups, optionalCompositionOffset(env, info)), &result);
        return result;
    });
}

napi_value TakeSentenceTrace(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto trace = takeSentenceTrace(handleValue(env, args[0]), int64Value(env, args[1], "sequence"));
        napi_value result = nullptr;
        napi_create_string_utf8(env, trace.c_str(), trace.size(), &result);
        return result;
    });
}

napi_value TakeSentenceAutoCommit(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        return utf16String(env, takeSentenceAutoCommit(
            handleValue(env, args[0]), int64Value(env, args[1], "sequence"), optionalCompositionOffset(env, info)));
    });
}

napi_value DecodeSentence(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        napi_value result = nullptr;
        napi_get_boolean(env, decodeSentence(handleValue(env, args[0])), &result);
        return result;
    });
}

napi_value SentenceDecodePending(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        napi_value result = nullptr;
        napi_get_boolean(env, sentenceDecodePending(handleValue(env, args[0])), &result);
        return result;
    });
}

napi_value RequestSentenceDecode(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        napi_value result = nullptr;
        napi_create_int64(
            env,
            static_cast<std::int64_t>(requestSentenceDecode(handleValue(env, args[0]))),
            &result);
        return result;
    });
}

napi_value SetSentenceDecodeListener(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto handle = handleValue(env, args[0]);
        napi_valuetype type = napi_undefined;
        if (napi_typeof(env, args[1], &type) != napi_ok) {
            throw std::runtime_error("cannot inspect decode listener");
        }
        removeDecodeListener(env, handle);
        if (type != napi_function) {
            napi_value undefined = nullptr;
            napi_get_undefined(env, &undefined);
            return undefined;
        }

        auto listener = std::make_shared<DecodeListener>();
        listener->env = env;
        listener->handle = handle;
        napi_value resourceName = nullptr;
        napi_create_string_utf8(env, "tigerSentenceDecode", NAPI_AUTO_LENGTH, &resourceName);
        if (napi_create_threadsafe_function(
                env,
                args[1],
                nullptr,
                resourceName,
                0,
                1,
                nullptr,
                nullptr,
                nullptr,
                callDecodeListener,
                &listener->tsfn) != napi_ok) {
            throw std::runtime_error("cannot create decode listener");
        }
        napi_unref_threadsafe_function(env, listener->tsfn);
        {
            std::lock_guard<std::mutex> lock(decodeListenersMutex);
            decodeListeners[{env, handle}] = listener;
        }
        setSentenceDecodeCallback(handle, [listener](std::uint64_t sequence, bool applied) {
            if (!listener->active.load(std::memory_order_acquire)) {
                return;
            }
            auto completion = std::make_unique<DecodeCompletion>();
            completion->listener = listener;
            completion->sequence = sequence;
            completion->applied = applied;
            const auto raw = completion.get();
            if (napi_call_threadsafe_function(
                    listener->tsfn,
                    raw,
                    napi_tsfn_nonblocking) == napi_ok) {
                completion.release();
            }
        });
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value GetSnapshot(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        const auto handle = handleValue(env, args[0]);
        const bool pageOnly = optionalBoolArg(env, info, 1, false);
        const auto start = std::chrono::steady_clock::now();
        const auto data = snapshot(handle, pageOnly);
        auto object = makeSnapshot(env, data);
        addSnapshotNapiMicros(
            handle,
            static_cast<std::uint64_t>(std::chrono::duration_cast<std::chrono::microseconds>(
                std::chrono::steady_clock::now() - start).count()));
        return object;
    });
}

napi_value Cancel(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        cancel(handleValue(env, args[0]));
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value FocusChanged(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        focusChanged(handleValue(env, args[0]));
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value LoadModel(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        std::u16string error;
        const bool ok = loadModel(
            handleValue(env, args[0]),
            stringFromValue(env, args[1], "modelPath"),
            error);
        napi_value object = nullptr;
        napi_create_object(env, &object);
        setBool(env, object, "ok", ok);
        setString(env, object, "error", error);
        return object;
    });
}

napi_value UnloadModel(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        unloadModel(handleValue(env, args[0]));
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value GetStatus(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        return makeStatus(env, status(handleValue(env, args[0])));
    });
}

napi_value ConfigureShortcut(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto handle = handleValue(env, args[0]);
        const auto options = args[1];
        tiger::SentenceSettings sentence;
        sentence.minimumRetainedRaw = std::clamp(intProperty(env, options, "minimumRetainedRaw", 0), 0, 32);
        sentence.minimumCommitCharacters = std::clamp(intProperty(env, options, "minimumCommitCharacters", 1), 1, 5);
        sentence.autoSelectMinCodeLength = std::clamp(intProperty(env, options, "autoSelectMinCodeLength", 3), 0, 4);
        sentence.commonCharacterLimit = std::clamp(intProperty(env, options, "commonCharacterLimit", 1500), 0, 20000);
        if (hasProperty(env, options, "fullCodeWhitelist")) {
            sentence.fullCodeWhitelist = string16FromValue(env, property(env, options, "fullCodeWhitelist"), "fullCodeWhitelist");
        }
        const bool ok = configureShortcut(
            handle,
            intProperty(env, options, "maxCodeLength", 4),
            intProperty(env, options, "pageSize", 5),
            boolProperty(env, options, "shiftToggle", true),
            boolProperty(env, options, "englishPunctuation", false),
            boolProperty(env, options, "showComment", true),
            boolProperty(env, options, "tabClear", true),
            boolProperty(env, options, "clearOnNoCode", true),
            boolProperty(env, options, "mixedInput", false),
            boolProperty(env, options, "autoCommit", true),
            boolProperty(env, options, "selfLearning", true),
            boolProperty(env, options, "commonCharsetOnly", false), sentence);
        napi_value result = nullptr;
        napi_get_boolean(env, ok, &result);
        return result;
    });
}

napi_value SetPrivateInput(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        setPrivateInput(handleValue(env, args[0]), boolValue(env, args[1]));
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value SetTraditionalMode(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        napi_value result = nullptr;
        napi_get_boolean(
            env,
            setTraditionalMode(
                handleValue(env, args[0]),
                static_cast<int>(int64Value(env, args[1], "traditional mode"))),
            &result);
        return result;
    });
}

napi_value ConvertTraditionalText(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        return utf16String(
            env,
            convertTraditionalText(
                string16FromValue(env, args[0], "text"),
                static_cast<int>(int64Value(env, args[1], "traditional mode"))));
    });
}

napi_value ClearLearning(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        napi_value result = nullptr;
        napi_get_boolean(env, clearLearning(handleValue(env, args[0])), &result);
        return result;
    });
}

napi_value GetLearningCount(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 1);
        napi_value result = nullptr;
        napi_create_double(
            env,
            static_cast<double>(learningCount(handleValue(env, args[0]))),
            &result);
        return result;
    });
}

napi_value SetPerformanceDiagnostics(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        setPerformanceDiagnostics(handleValue(env, args[0]), boolValue(env, args[1]));
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value BeginPerformanceRequest(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto requestId = int64Value(env, args[1], "performance request ID");
        if (requestId <= 0) {
            throw std::runtime_error("performance request ID must be positive");
        }
        beginPerformanceRequest(
            handleValue(env, args[0]),
            static_cast<std::uint64_t>(requestId));
        napi_value undefined = nullptr;
        napi_get_undefined(env, &undefined);
        return undefined;
    });
}

napi_value GetPerformanceMetrics(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 2);
        const auto requestId = int64Value(env, args[1], "performance request ID");
        if (requestId <= 0) {
            throw std::runtime_error("performance request ID must be positive");
        }
        return makePerformanceMetrics(env, performanceMetrics(
            handleValue(env, args[0]),
            static_cast<std::uint64_t>(requestId)));
    });
}

napi_value CopyRawFile(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 4);
        const auto fd = int64Value(env, args[0], "source fd");
        const auto offset = int64Value(env, args[1], "offset");
        const auto length = int64Value(env, args[2], "length");
        if (fd < 0 || offset < 0 || length < 0) {
            throw std::runtime_error("file range must be non-negative");
        }
        const bool ok = copyRawFile(
            static_cast<int>(fd),
            static_cast<std::uint64_t>(offset),
            static_cast<std::uint64_t>(length),
            stringFromValue(env, args[3], "destination"));
        napi_value result = nullptr;
        napi_get_boolean(env, ok, &result);
        return result;
    });
}

napi_value GzipRawFileSize(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 3);
        const auto fd = int64Value(env, args[0], "source fd");
        const auto offset = int64Value(env, args[1], "offset");
        const auto length = int64Value(env, args[2], "length");
        if (fd < 0 || offset < 0 || length < 0) {
            throw std::runtime_error("file range must be non-negative");
        }
        napi_value result = nullptr;
        napi_create_double(
            env,
            static_cast<double>(gzipRawFileSize(
                static_cast<int>(fd),
                static_cast<std::uint64_t>(offset),
                static_cast<std::uint64_t>(length))),
            &result);
        return result;
    });
}

napi_value RawFileSha256(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 3);
        const auto fd = int64Value(env, args[0], "source fd");
        const auto offset = int64Value(env, args[1], "offset");
        const auto length = int64Value(env, args[2], "length");
        if (fd < 0 || offset < 0 || length < 0) {
            throw std::runtime_error("file range must be non-negative");
        }
        const auto digest = rawFileSha256(
            static_cast<int>(fd),
            static_cast<std::uint64_t>(offset),
            static_cast<std::uint64_t>(length));
        if (digest.empty()) {
            throw std::runtime_error("cannot hash file range");
        }
        napi_value result = nullptr;
        napi_create_string_utf8(env, digest.c_str(), digest.size(), &result);
        return result;
    });
}

napi_value InflateRawFile(napi_env env, napi_callback_info info) {
    return guard(env, [&]() {
        const auto args = getArgs(env, info, 4);
        const auto fd = int64Value(env, args[0], "source fd");
        const auto offset = int64Value(env, args[1], "offset");
        const auto length = int64Value(env, args[2], "length");
        if (fd < 0 || offset < 0 || length < 0) {
            throw std::runtime_error("file range must be non-negative");
        }
        napi_value result = nullptr;
        napi_create_double(
            env,
            static_cast<double>(inflateRawFile(
                static_cast<int>(fd),
                static_cast<std::uint64_t>(offset),
                static_cast<std::uint64_t>(length),
                stringFromValue(env, args[3], "destination"))),
            &result);
        return result;
    });
}

} // namespace

EXTERN_C_START
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        { "getVersion", nullptr, GetVersion, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "createEngine", nullptr, CreateEngine, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "destroyEngine", nullptr, DestroyEngine, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "processKey", nullptr, ProcessKey, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "processLetterGroup", nullptr, ProcessLetterGroup, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "selectCandidate", nullptr, SelectCandidate, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "selectCandidateChecked", nullptr, SelectCandidateChecked, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setChinese", nullptr, SetChinese, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setCompositionRaw", nullptr, SetCompositionRaw, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setCompositionGroups", nullptr, SetCompositionGroups, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "takeSentenceTrace", nullptr, TakeSentenceTrace, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "takeSentenceAutoCommit", nullptr, TakeSentenceAutoCommit, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "decodeSentence", nullptr, DecodeSentence, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "sentenceDecodePending", nullptr, SentenceDecodePending, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "requestSentenceDecode", nullptr, RequestSentenceDecode, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setSentenceDecodeListener", nullptr, SetSentenceDecodeListener, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getSnapshot", nullptr, GetSnapshot, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "cancel", nullptr, Cancel, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "focusChanged", nullptr, FocusChanged, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "loadModel", nullptr, LoadModel, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "unloadModel", nullptr, UnloadModel, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getStatus", nullptr, GetStatus, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "configureShortcut", nullptr, ConfigureShortcut, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setPrivateInput", nullptr, SetPrivateInput, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setTraditionalMode", nullptr, SetTraditionalMode, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "convertTraditionalText", nullptr, ConvertTraditionalText, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "clearLearning", nullptr, ClearLearning, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getLearningCount", nullptr, GetLearningCount, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "setPerformanceDiagnostics", nullptr, SetPerformanceDiagnostics, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "beginPerformanceRequest", nullptr, BeginPerformanceRequest, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getPerformanceMetrics", nullptr, GetPerformanceMetrics, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "copyRawFile", nullptr, CopyRawFile, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "gzipRawFileSize", nullptr, GzipRawFileSize, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "rawFileSha256", nullptr, RawFileSha256, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "inflateRawFile", nullptr, InflateRawFile, nullptr, nullptr, nullptr, napi_default, nullptr }
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}
EXTERN_C_END

static napi_module tigerModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "tiger_ime",
    .nm_priv = ((void*)0),
    .reserved = { 0 },
};

extern "C" __attribute__((constructor)) void RegisterTigerImeModule(void) {
    napi_module_register(&tigerModule);
}
