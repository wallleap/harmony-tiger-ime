#pragma once
#include <algorithm>
#include <string>
#include <string_view>
#include <vector>

namespace tiger {
inline bool groupedCodeToken(char16_t c) {
    return c >= 0xe000 && c <= 0xe0ff;
}
inline bool inputCodeToken(char16_t c) {
    return (c >= u'a' && c <= u'z') || groupedCodeToken(c);
}
inline std::u16string groupedCodeLetters(char16_t token) {
    static constexpr std::u16string_view table[] = {
        u"abc", u"def", u"ghi", u"jkl", u"mno", u"pqrs", u"tuv", u"wxyz",
        u"qw", u"er", u"ty", u"ui", u"op", u"as", u"df", u"gh", u"jk",
        u"zx", u"cv", u"bn", u"we", u"rt", u"io", u"sd", u"fg", u"xc"
    };
    if (!groupedCodeToken(token)) return {};
    const auto index = static_cast<unsigned>(token - 0xe000);
    return index < sizeof(table) / sizeof(table[0]) ? std::u16string(table[index]) : std::u16string{};
}
inline bool groupedCodeMatches(char16_t token, char16_t letter) {
    if (!groupedCodeToken(token)) return false;
    const auto letters = groupedCodeLetters(token);
    return letters.find(letter) != std::u16string_view::npos;
}
inline std::u16string normalizedGroupedLetters(std::u16string_view letters) {
    std::u16string result;
    result.reserve(letters.size());
    for (auto c : letters) {
        if (c >= u'A' && c <= u'Z') c += u'a' - u'A';
        if (c < u'a' || c > u'z') return {};
        result.push_back(c);
    }
    std::sort(result.begin(), result.end());
    result.erase(std::unique(result.begin(), result.end()), result.end());
    return result;
}
inline char16_t groupedCodeTokenFor(std::u16string_view letters) {
    const auto normalized = normalizedGroupedLetters(letters);
    if (normalized.empty() || normalized.size() > 4) return 0;
    for (unsigned token = 0xe000; token <= 0xe0ff; ++token) {
        const auto candidate = normalizedGroupedLetters(groupedCodeLetters(static_cast<char16_t>(token)));
        if (!candidate.empty() && candidate == normalized) return static_cast<char16_t>(token);
    }
    return 0;
}
inline bool groupedCodePresent(std::u16string_view code) {
    for (auto c : code) if (groupedCodeToken(c)) return true;
    return false;
}
inline std::u16string groupedCodeDisplayUnit(char16_t token) {
    if (!groupedCodeToken(token)) return std::u16string(1, token);
    return u'[' + groupedCodeLetters(token) + u']';
}
inline std::u16string groupedCodeDisplay(std::u16string_view code) {
    std::u16string result;
    for (auto c : code) result += groupedCodeDisplayUnit(c);
    return result;
}
inline std::vector<std::u16string> groupedCodeLetters(std::u16string_view code) {
    std::vector<std::u16string> result;
    result.reserve(code.size());
    for (auto c : code) {
        result.push_back(groupedCodeToken(c) ? groupedCodeLetters(c) : std::u16string(1, c));
    }
    return result;
}
}
