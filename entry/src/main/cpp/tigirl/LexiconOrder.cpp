#include "LexiconOrder.h"
#include "LearningFileExclusion.h"
#include "OrdinalCase.h"
#include <algorithm>
#include <iterator>
#include <stdexcept>

namespace tiger {
std::vector<std::filesystem::path> enumerateLexiconFiles(const std::filesystem::path& directory) {
    if (!std::filesystem::is_directory(directory)) {
        throw std::runtime_error("Missing table directory");
    }
    const auto root = std::filesystem::absolute(directory).lexically_normal();
    std::vector<std::filesystem::path> result;
    for (const auto& item : std::filesystem::directory_iterator(root)) {
        if (!item.is_regular_file()) {
            continue;
        }
        auto file = item.path();
        if (!isLearningFile(file.filename().u16string())) {
            result.push_back(std::move(file));
        }
    }
    std::sort(result.begin(), result.end(), [](const auto& left, const auto& right) {
        return left.filename().u16string() < right.filename().u16string();
    });
    return result;
}

std::vector<std::filesystem::path> orderedLexiconFiles(
    const std::filesystem::path& directory, const std::string& culture) {
    if (!std::filesystem::is_directory(directory)) {
        throw std::runtime_error("Missing table directory");
    }
    if (!culture.empty() && culture != "zh-CN" && culture != "zh_CN") {
        throw std::runtime_error("Unsupported table collation locale");
    }
    struct Row {
        std::filesystem::path path;
        std::u16string name;
        bool primary;
    };
    std::vector<Row> txt;
    std::vector<Row> yaml;
    const auto root = std::filesystem::absolute(directory).lexically_normal();
    auto schema = root.filename().u16string();
    if (schema.empty()) {
        schema = root.parent_path().filename().u16string();
    }
    const auto primaryTxt = ordinalCaseKey(schema + u".txt");
    const auto primaryYaml = ordinalCaseKey(schema + u".dict.yaml");
    for (const auto& file : enumerateLexiconFiles(root)) {
        auto name = file.filename().u16string();
        const auto folded = ordinalCaseKey(name);
        auto ends = [&](std::u16string_view suffix) {
            return folded.size() >= suffix.size() &&
                std::u16string_view(folded).substr(folded.size() - suffix.size()) == suffix;
        };
        const bool primary = folded == primaryTxt || folded == primaryYaml;
        if (ends(u".TXT")) {
            txt.push_back({file, std::move(name), primary});
        } else if (ends(u".DICT.YAML")) {
            yaml.push_back({file, std::move(name), primary});
        }
    }
    txt.insert(txt.end(), std::make_move_iterator(yaml.begin()), std::make_move_iterator(yaml.end()));
    std::stable_sort(txt.begin(), txt.end(), [](const Row& left, const Row& right) {
        if (left.primary != right.primary) {
            return left.primary;
        }
        return left.name < right.name;
    });
    std::vector<std::filesystem::path> result;
    result.reserve(txt.size());
    for (auto& row : txt) {
        result.push_back(std::move(row.path));
    }
    return result;
}
}
