#include "LexiconDirectory.h"
#include "LexiconSerialize.h"
#include "SentenceLexicon.h"
#include "SentenceSupplement.h"
#include "Text.h"

#include <cstdint>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <limits>
#include <map>
#include <stdexcept>
#include <string>
#include <vector>
#include <zlib.h>

using namespace tiger;

namespace {
bool space(char16_t c) {
    return (c >= 9 && c <= 13) || c == 32 || c == 0x85 || c == 0xa0 || c == 0x1680 ||
        (c >= 0x2000 && c <= 0x200a) || c == 0x2028 || c == 0x2029 || c == 0x202f ||
        c == 0x205f || c == 0x3000;
}

std::u16string_view trim(std::u16string_view text) {
    while (!text.empty() && space(text.front())) text.remove_prefix(1);
    while (!text.empty() && space(text.back())) text.remove_suffix(1);
    return text;
}

std::u16string withoutComment(std::u16string_view text) {
    std::u16string result;
    int slashes = 0;
    for (auto c : text) {
        if (c == u'#') {
            if (slashes % 2) {
                result.pop_back();
                result += c;
                slashes = 0;
                continue;
            }
            break;
        }
        result += c;
        slashes = c == u'\\' ? slashes + 1 : 0;
    }
    return result;
}

bool weight(std::u16string_view text, std::int64_t& result) {
    auto numericSpace = [](char16_t c) { return c == 32 || (c >= 9 && c <= 13); };
    while (!text.empty() && numericSpace(text.front())) text.remove_prefix(1);
    bool negative = false;
    if (!text.empty() && (text.front() == u'+' || text.front() == u'-')) {
        negative = text.front() == u'-';
        text.remove_prefix(1);
    }
    if (text.empty() || text.front() < u'0' || text.front() > u'9') return false;
    std::uint64_t value = 0;
    while (!text.empty() && text.front() >= u'0' && text.front() <= u'9') {
        value = value * 10 + static_cast<unsigned>(text.front() - u'0');
        if (value > static_cast<std::uint64_t>(std::numeric_limits<std::int64_t>::max())) return false;
        text.remove_prefix(1);
    }
    while (!text.empty() && numericSpace(text.front())) text.remove_prefix(1);
    while (!text.empty() && text.front() == 0) text.remove_prefix(1);
    if (!text.empty() || negative || value == 0) return false;
    result = static_cast<std::int64_t>(value);
    return true;
}

std::vector<SentenceSupplementEntry> parseSupplements(std::u16string_view text) {
    std::vector<SentenceSupplementEntry> result;
    std::map<std::u16string, std::size_t> indices;
    while (!text.empty()) {
        const auto end = text.find_first_of(u"\r\n");
        auto line = trim(withoutComment(text.substr(0, end)));
        if (end == text.npos) text = {};
        else text.remove_prefix(end + 1);
        if (line.empty()) continue;
        std::vector<std::u16string_view> parts;
        while (!line.empty()) {
            const auto next = line.find_first_of(u" \t");
            if (next) parts.push_back(line.substr(0, next));
            if (next == line.npos) break;
            line.remove_prefix(next + 1);
        }
        if (parts.empty() || parts.size() > 2) continue;
        const auto value = trim(parts[0]);
        std::int64_t score = 1000;
        if (value.empty() || (parts.size() == 2 && !weight(parts[1], score))) continue;
        auto entry = SentenceSupplementEntry::create(std::u16string(value), score);
        auto [it, inserted] = indices.emplace(entry.text, result.size());
        if (inserted) result.push_back(std::move(entry));
        else result[it->second] = std::move(entry);
    }
    return result;
}

void writeBytes(const std::filesystem::path& path, const std::vector<std::uint8_t>& bytes) {
    gzFile output = gzopen(path.string().c_str(), "wb9");
    if (output == nullptr) throw std::runtime_error("Cannot write " + path.string());
    const auto written = gzwrite(output, bytes.data(), static_cast<unsigned>(bytes.size()));
    const auto closed = gzclose(output);
    if (written != static_cast<int>(bytes.size()) || closed != Z_OK) {
        throw std::runtime_error("Cannot write " + path.string());
    }
}

}

int main(int argc, char** argv) {
    if (argc != 4) {
        std::cerr << "usage: tiger_data_build <schema-dir> <pinyin-dir> <output-dir>\n";
        return 2;
    }
    try {
        const std::filesystem::path schema = argv[1];
        const std::filesystem::path pinyin = argv[2];
        const std::filesystem::path output = argv[3];
        std::filesystem::create_directories(output);

        const auto imported = importLexiconDirectory(schema, pinyin, "zh-CN");
        writeBytes(output / "main.tcd.gz", serializeImportedLexicon(imported));

        auto entries = imported.main;
        for (auto& entry : entries) {
            for (auto& value : entry.candidates) {
                const auto split = value.find(u'\x1e');
                if (split != value.npos) value = value.substr(split + 1);
            }
        }
        writeBytes(output / "main.tcd.sentence.tcd.gz",
            serializeImportedLexicon(prepareSentenceLexicon(entries)));

        const auto supplementPath = schema / std::filesystem::path(u"补充语料.txt");
        const auto supplementText = std::filesystem::is_regular_file(supplementPath)
            ? readUnicodeFile(supplementPath) : std::u16string{};
        const auto graph = SentenceSupplementMatcher(parseSupplements(supplementText)).serializeGraph();
        writeBytes(output / "main.tcd.supplement.tcd.gz", serializeImportedLexicon(graph));

        std::cout << "dictionary=" << imported.main.size()
                  << " sentence=" << entries.size()
                  << " supplement=" << supplementText.size() << '\n';
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "data build failure: " << error.what() << '\n';
        return 1;
    }
}
