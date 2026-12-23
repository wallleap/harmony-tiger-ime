#pragma once
#include <cstdint>
#include <string_view>

namespace tiger {
namespace detail {
#include "CommonCharset.inc"
inline bool commonCharsetContains(char32_t codepoint) {
    if (codepoint > 0xffff) return false;
    const auto index = static_cast<std::uint32_t>(codepoint);
    return (commonCharsetBits[index >> 5] >> (index & 31)) & 1u;
}
}
// True when the candidate output is exactly one CJK ideograph that is not part
// of the common (GB2312 level-1) charset. Multi-character phrases, symbols and
// ASCII pass through unfiltered; non-BMP extensions are never common.
inline bool filteredByCommonCharset(std::u16string_view text) {
    char32_t codepoint = 0;
    if (text.size() == 1) {
        const auto ch = text.front();
        if (ch >= 0xd800 && ch <= 0xdfff) return false;
        codepoint = static_cast<char32_t>(ch);
    } else if (text.size() == 2 && text[0] >= 0xd800 && text[0] <= 0xdbff &&
               text[1] >= 0xdc00 && text[1] <= 0xdfff) {
        codepoint = 0x10000 + ((text[0] - 0xd800) << 10) + (text[1] - 0xdc00);
    } else {
        return false;
    }
    // Kangxi/CJK radicals (U+2E80-U+2FDF) are glyph components, not everyday
    // characters; ideographs start at U+4E00. 〇 and symbols below 2E80 pass.
    const bool radical = codepoint >= 0x2e80 && codepoint <= 0x2fdf;
    if (!radical && codepoint < 0x4e00) return false;
    return !detail::commonCharsetContains(codepoint);
}
}
