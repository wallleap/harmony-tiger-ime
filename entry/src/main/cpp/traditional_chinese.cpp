#include "traditional_chinese.h"

#include <algorithm>
#include <initializer_list>

namespace tigerime {
namespace {

struct TrieEdge {
    std::uint16_t label;
    std::uint32_t child;
};

struct TrieNode {
    std::uint32_t edgeBegin;
    std::uint32_t edgeCount;
    std::uint32_t valueOffset;
    std::uint32_t valueLength;
};

struct TrieDictionary {
    const TrieNode* nodes;
    std::uint32_t nodeCount;
    const TrieEdge* edges;
    std::uint32_t edgeCount;
    const char16_t* values;
    const std::uint64_t* firstChars;
};

#include "traditional_data.inc"

struct Match {
    bool found = false;
    std::size_t keyLength = 0;
    const char16_t* value = nullptr;
    std::size_t valueLength = 0;
};

constexpr std::size_t kCacheMaximumEntries = 1024;
constexpr std::size_t kCacheMaximumKeyUnits = 64 * 1024;

bool isFirstCharCandidate(const TrieDictionary& dictionary, std::uint16_t unit) {
    return (dictionary.firstChars[unit >> 6] & (std::uint64_t{1} << (unit & 63))) != 0;
}

Match matchPrefix(
    const TrieDictionary& dictionary,
    std::u16string_view text,
    std::size_t start) {
    Match best;
    if (start >= text.size()) {
        return best;
    }
    const auto first = static_cast<std::uint16_t>(text[start]);
    if (!isFirstCharCandidate(dictionary, first)) {
        return best;
    }

    std::uint32_t nodeIndex = 0;
    std::size_t position = start;
    while (position < text.size()) {
        const TrieNode& node = dictionary.nodes[nodeIndex];
        if (node.valueLength > 0) {
            best.found = true;
            best.keyLength = position - start;
            best.value = dictionary.values + node.valueOffset;
            best.valueLength = node.valueLength;
        }

        const auto label = static_cast<std::uint16_t>(text[position]);
        const TrieEdge* begin = dictionary.edges + node.edgeBegin;
        const TrieEdge* end = begin + node.edgeCount;
        const TrieEdge* found = std::lower_bound(
            begin,
            end,
            label,
            [](const TrieEdge& edge, std::uint16_t target) {
                return edge.label < target;
            });
        if (found == end || found->label != label) {
            break;
        }
        nodeIndex = found->child;
        ++position;
    }

    const TrieNode& finalNode = dictionary.nodes[nodeIndex];
    if (position > start && finalNode.valueLength > 0) {
        best.found = true;
        best.keyLength = position - start;
        best.value = dictionary.values + finalNode.valueOffset;
        best.valueLength = finalNode.valueLength;
    }
    return best;
}

void appendValue(std::u16string* output, const Match& match) {
    output->append(match.value, match.valueLength);
}

void appendSingleDictionary(
    std::u16string_view input,
    const TrieDictionary& dictionary,
    std::u16string* output) {
    std::size_t position = 0;
    while (position < input.size()) {
        const Match match = matchPrefix(dictionary, input, position);
        if (match.found) {
            appendValue(output, match);
            position += match.keyLength;
        } else {
            output->push_back(input[position]);
            ++position;
        }
    }
}

void appendShortCircuit(
    std::u16string_view input,
    std::initializer_list<const TrieDictionary*> dictionaries,
    std::u16string* output) {
    std::size_t position = 0;
    while (position < input.size()) {
        Match selected;
        for (const TrieDictionary* dictionary : dictionaries) {
            selected = matchPrefix(*dictionary, input, position);
            if (selected.found) {
                break;
            }
        }
        if (selected.found) {
            appendValue(output, selected);
            position += selected.keyLength;
        } else {
            output->push_back(input[position]);
            ++position;
        }
    }
}

void appendBaseConversion(std::u16string_view input, std::u16string* output) {
    appendShortCircuit(input, {&kBasePhrases, &kStCharacters}, output);
}

bool needsNormalization(std::u16string_view input) {
    for (const char16_t unit : input) {
        if (isFirstCharCandidate(kCjkCompatibility, static_cast<std::uint16_t>(unit))) {
            return true;
        }
    }
    return false;
}

std::u16string normalizeCompatibility(std::u16string_view input) {
    if (!needsNormalization(input)) {
        return std::u16string(input);
    }
    std::u16string normalized;
    normalized.reserve(input.size() + input.size() / 8 + 4);
    appendSingleDictionary(input, kCjkCompatibility, &normalized);
    return normalized;
}

void appendVariantStage(
    std::u16string_view input,
    int mode,
    std::u16string* output) {
    if (mode == kTraditionalModeTaiwan) {
        appendShortCircuit(
            input,
            {&kTwPhrases, &kTwVariantsPhrases, &kTwVariants},
            output);
        return;
    }
    if (mode == kTraditionalModeHongKong) {
        appendShortCircuit(input, {&kHkVariantsPhrases, &kHkVariants}, output);
    }
}

void appendSegmentedConversion(
    std::u16string_view input,
    int mode,
    std::u16string* output) {
    std::u16string unmatched;
    std::size_t position = 0;
    while (position < input.size()) {
        const Match phrase = matchPrefix(kBasePhrases, input, position);
        if (phrase.found) {
            const std::u16string_view baseValue(phrase.value, phrase.valueLength);
            appendVariantStage(baseValue, mode, output);
            position += phrase.keyLength;
            continue;
        }

        const std::size_t runStart = position++;
        while (position < input.size() &&
            !matchPrefix(kBasePhrases, input, position).found) {
            ++position;
        }
        unmatched.clear();
        appendBaseConversion(
            input.substr(runStart, position - runStart),
            &unmatched);
        appendVariantStage(unmatched, mode, output);
    }
}

std::u16string convertUncached(std::u16string_view text, int mode) {
    if (mode == kTraditionalModeOff || text.empty()) {
        return std::u16string(text);
    }
    const std::u16string normalized = normalizeCompatibility(text);
    std::u16string output;
    output.reserve(normalized.size() + normalized.size() / 8 + 4);
    if (mode == kTraditionalModeGeneral) {
        appendBaseConversion(normalized, &output);
        return output;
    }
    appendSegmentedConversion(normalized, mode, &output);
    return output;
}

}  // namespace

int normalizeTraditionalMode(int mode) {
    if (mode == kTraditionalModeGeneral ||
        mode == kTraditionalModeTaiwan ||
        mode == kTraditionalModeHongKong) {
        return mode;
    }
    return kTraditionalModeOff;
}

std::u16string convertTraditional(std::u16string_view text, int mode) {
    return convertUncached(text, normalizeTraditionalMode(mode));
}

void TraditionalConverterCache::clear() {
    clearLocked();
    mode_ = kTraditionalModeOff;
}

void TraditionalConverterCache::clearLocked() {
    totalKeyUnits_ = 0;
    order_.clear();
    index_.clear();
}

void TraditionalConverterCache::touch(std::list<Entry>::iterator entry) {
    order_.splice(order_.begin(), order_, entry);
}

void TraditionalConverterCache::evictIfNeeded(std::size_t incomingUnits) {
    while (!order_.empty() &&
        (order_.size() >= kCacheMaximumEntries ||
            totalKeyUnits_ + incomingUnits > kCacheMaximumKeyUnits)) {
        const Entry& oldest = order_.back();
        totalKeyUnits_ -= oldest.key.size();
        index_.erase(oldest.key);
        order_.pop_back();
    }
}

std::u16string TraditionalConverterCache::convert(
    std::u16string_view text,
    int mode,
    bool* cacheHit) {
    const int normalizedMode = normalizeTraditionalMode(mode);
    if (cacheHit != nullptr) {
        *cacheHit = false;
    }
    if (normalizedMode == kTraditionalModeOff || text.empty()) {
        return std::u16string(text);
    }
    if (normalizedMode != mode_) {
        clearLocked();
        mode_ = normalizedMode;
    }

    const auto found = index_.find(text);
    if (found != index_.end()) {
        touch(found->second);
        if (cacheHit != nullptr) {
            *cacheHit = true;
        }
        return found->second->value;
    }

    std::u16string value = convertUncached(text, normalizedMode);
    if (text.size() <= kCacheMaximumKeyUnits) {
        evictIfNeeded(text.size());
        const std::u16string lookupKey(text);
        order_.push_front(Entry{lookupKey, value});
        index_.emplace(lookupKey, order_.begin());
        totalKeyUnits_ += lookupKey.size();
    }
    return value;
}

}  // namespace tigerime
