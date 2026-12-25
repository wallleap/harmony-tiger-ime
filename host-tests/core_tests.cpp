#include "Dictionary.h"
#include "Engine.h"
#include "GroupedCode.h"
#include "LexiconDirectory.h"
#include "LexiconImport.h"
#include "LexiconSerialize.h"
#include "SentenceDecoder.h"
#include "SentenceFivegram.h"
#include "SentenceLexicon.h"
#include "SentenceSession.h"
#include "Text.h"
#include "UppercaseText.h"
#include "ime_bridge.h"

#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <limits>
#include <map>
#include <stdexcept>
#include <string>
#include <thread>
#include <fcntl.h>
#include <unistd.h>
#include <zlib.h>

using namespace tiger;

namespace {
void require(bool value, const char* reason) {
    if (!value) {
        throw std::runtime_error(reason);
    }
}

std::filesystem::path writeFixture(
    const std::filesystem::path& directory,
    const ImportedLexicon& lexicon,
    const std::u16string& name) {
    const auto bytes = serializeImportedLexicon(lexicon);
    const auto path = directory / name;
    std::ofstream output(path, std::ios::binary);
    output.write(reinterpret_cast<const char*>(bytes.data()), static_cast<std::streamsize>(bytes.size()));
    require(static_cast<bool>(output), "fixture write failed");
    return path;
}

template<class T>
void writeLittle(std::vector<unsigned char>& bytes, std::size_t offset, T value) {
    require(offset + sizeof(T) <= bytes.size(), "fixture offset out of range");
    std::memcpy(bytes.data() + offset, &value, sizeof(T));
}

std::filesystem::path writeEmptyFivegram(
    const std::filesystem::path& directory,
    std::vector<std::string>& tokens) {
    tokens = {"<unk>", "<s>", "</s>"};
    for (int id = 3; id < 64; ++id) {
        tokens.push_back("t" + std::to_string(id));
    }
    std::vector<unsigned char> vocab;
    for (std::size_t id = 0; id < tokens.size(); ++id) {
        const auto size = static_cast<std::uint16_t>(tokens[id].size());
        const auto at = vocab.size();
        vocab.resize(at + 2 + size + 2, 0);
        std::memcpy(vocab.data() + at, &size, sizeof(size));
        std::memcpy(vocab.data() + at + 2, tokens[id].data(), size);
        vocab[at + 2 + size] = static_cast<unsigned char>(10 + id);
    }
    constexpr std::size_t headerSize = 256;
    constexpr std::size_t bucketCount = 256;
    constexpr std::size_t bucketMetaSize = 40;
    const auto vocabOffset = headerSize;
    const auto directoryOffset = vocabOffset + vocab.size();
    const auto length = directoryOffset + bucketCount * bucketMetaSize;
    std::vector<unsigned char> bytes(length, 0);
    std::memcpy(bytes.data(), "TCSKNM03", 8);
    writeLittle(bytes, 8, std::uint32_t{2});
    writeLittle(bytes, 12, std::uint32_t{headerSize});
    writeLittle(bytes, 16, static_cast<std::uint64_t>(length));
    writeLittle(bytes, 24, std::uint32_t{5});
    writeLittle(bytes, 28, static_cast<std::uint32_t>(tokens.size()));
    writeLittle(bytes, 32, std::uint32_t{bucketCount});
    writeLittle(bytes, 36, std::uint32_t{16});
    writeLittle(bytes, 40, static_cast<std::uint64_t>(vocabOffset));
    writeLittle(bytes, 48, static_cast<std::uint64_t>(vocab.size()));
    writeLittle(bytes, 56, std::uint16_t{0});
    writeLittle(bytes, 58, std::uint16_t{1});
    writeLittle(bytes, 60, std::uint16_t{2});
    writeLittle(bytes, 160, std::int32_t{0});
    writeLittle(bytes, 164, std::uint32_t{1000});
    for (std::size_t section = 0; section < 4; ++section) {
        writeLittle(bytes, 64 + section * 24, static_cast<std::uint64_t>(directoryOffset));
    }
    std::memcpy(bytes.data() + vocabOffset, vocab.data(), vocab.size());
    const auto path = directory / u"empty-fivegram.tcs";
    std::ofstream output(path, std::ios::binary);
    output.write(reinterpret_cast<const char*>(bytes.data()), static_cast<std::streamsize>(bytes.size()));
    require(static_cast<bool>(output), "fivegram fixture write failed");
    return path;
}

KeyResult tap(Engine& engine, int vk, const SentencePathQueries& queries, bool shift = false) {
    KeyEvent down;
    down.vk = vk;
    down.shift = shift;
    auto result = engine.process(down, queries);
    if (result.awaitSentenceDecode) {
        result = engine.process(down, queries);
        require(!result.awaitSentenceDecode, "sentence decode did not become ready");
    }
    KeyEvent up = down;
    up.down = false;
    engine.process(up, queries);
    return result;
}

void testImporterMergesRows() {
    auto parsed = parseLexiconRows(u"我\two\t100\n我们\twom\t50\n我们\twom\t30\n", false);
    auto imported = buildImportedLexicon(parsed, nullptr);
    require(imported.main.size() == 2, "coded row count");
    require(imported.main[0].code == u"wo", "frequency ordering");
    require(imported.main[0].candidates.size() == 1, "duplicate candidate merge");
    require(imported.construct.count(u"我") == 1, "single character construction");
    require(imported.construct.at(u"我") == u"wo", "single character construction code");
}

void testAnnotationKeepsMultiPronunciations() {
    std::map<std::u16string, std::u16string> comments;
    appendImportedAnnotations(comments,
        u"行\tháng xíng\n重\tzhòng chóng\n音\tyīn\n的\t基本\n", false);
    require(comments.at(u"行") == u"háng xíng", "multi pronunciation preserved");
    require(comments.at(u"重") == u"zhòng chóng", "zhong multi pronunciation preserved");
    require(comments.at(u"音") == u"yīn", "single pronunciation unchanged");
    require(comments.at(u"的") == u"基本", "category annotation unchanged");
    appendImportedAnnotations(comments, u"行\thàng\n", false);
    require(comments.at(u"行") == u"háng xíng hàng", "later file appends with space");
    std::map<std::u16string, std::u16string> splits;
    appendImportedAnnotations(splits, u"行\t彳亍\n", true);
    appendImportedAnnotations(splits, u"行\t彳 亍\n", true);
    require(splits.at(u"行") == u"彳 亍", "split map overwrites");
}

void testFullCodeSkipsSymbolPrefixes() {
    auto parsed = parseLexiconRows(
        u"音\txy\n音\txyx\t10\n音\t/kx\n引\tbgs\n引\t;aaaa\n印\tbfz\n印\tbfzj\n", false);
    const auto imported = buildImportedLexicon(parsed, nullptr);
    require(imported.fullCodes.count(u"音") == 1, "yin full code present");
    require(imported.fullCodes.at(u"音") == u"xyx", "slash code must not win yin full code");
    require(imported.fullCodes.at(u"引") == u"bgs", "semicolon code must not win yin full code");
    require(imported.fullCodes.at(u"印") == u"bfzj", "longest ordinary code still wins");
}

void testUppercaseAndTimerParsing() {
    require(uppercaseCurrency(u"S123.45") == u"壹佰贰拾叁元肆角伍分", "uppercase currency");
    require(uppercaseCurrency(u"S0") == u"", "uppercase zero currency");
    require(uppercaseCurrency(u"S0.005") == u"壹分", "uppercase currency rounding");
    require(numericUppercasePrefix(u"D1.5"), "numeric prefix decimal");
    require(numericUppercasePrefix(u"D1."), "numeric prefix trailing dot");
    require(numericUppercasePrefix(u"D1e2"), "numeric prefix exponent");
    require(!numericUppercasePrefix(u"Ds1"), "numeric prefix rejects timer");
    const auto timer = parseManualTimer(u"Ds1.5");
    require(timer.matched && timer.milliseconds == 90000, "timer minutes");
    const auto trailing = parseManualTimer(u"DS1.");
    require(!trailing.matched, "timer trailing dot rejected");
    const auto decimalZero = parseManualTimer(u"Ds1.0");
    require(decimalZero.matched && decimalZero.milliseconds == 60000, "timer decimal minutes");
    const auto fractional = parseManualTimer(u"Ds.5");
    require(fractional.matched && fractional.milliseconds == 30000, "timer leading dot");
    const auto newline = parseManualTimer(u"Ds1\n");
    require(newline.matched && newline.milliseconds == 60000, "timer single newline");
    const auto overflow = parseManualTimer(u"Ds999999999999999999999999999999");
    require(overflow.matched && overflow.milliseconds == std::numeric_limits<int>::max(),
        "timer overflow clamp");
    const auto zero = parseManualTimer(u"Ds0");
    require(zero.matched && zero.milliseconds < 0, "timer zero unparsed");
}

void testDictionaryRoundTripAndTyping(const std::filesystem::path& directory) {
    const auto path = writeFixture(directory, buildImportedLexicon(parseLexiconRows(
        u"我\two\t100\n们\tmen\t90\n我们\twom\t80\n你好\tnh\t70\n", false)), u"ordinary.tcd");
    auto dictionary = Dictionary::Open(path);
    require(dictionary->count(Section::Main) >= 4, "dictionary main section count");
    const auto wo = dictionary->find(Section::Main, u"wo");
    require(wo.count == 1 && std::u16string(dictionary->value(wo, 0)) == u"我", "dictionary lookup");

    Config config;
    config.defaultChinese = true;
    config.maxCodeLength = 4;
    config.pageSize = 5;
    Engine engine(dictionary, config);
    SentencePathQueries none;
    tap(engine, 'W', none);
    tap(engine, 'O', none);
    auto snapshot = engine.snapshot();
    require(snapshot.candidates.size() >= 1, "ordinary candidates present");
    require(snapshot.candidates[0].commit == u"我", "highest frequency candidate first");
    auto committed = tap(engine, 32, none);
    require(committed.commit == u"我", "space commits candidate");
}

void testCommonCharsetFilter(const std::filesystem::path& directory) {
    auto imported = buildImportedLexicon(parseLexiconRows(
        u"丁\tq\t100\n龘\tq\t90\n龘丁\tqd\t80\n", false));
    imported.comments[u"丁"] = u"dīng 基本";
    imported.comments[u"龘"] = u"dá 基本";
    imported.comments[u"龘丁"] = u"dádīng 基本";
    const auto path = writeFixture(directory, imported, u"charset.tcd");
    auto dictionary = Dictionary::Open(path);
    Config config;
    config.defaultChinese = true;
    config.maxCodeLength = 4;
    config.pageSize = 10;
    SentencePathQueries none;

    Engine full(dictionary, config);
    tap(full, 'Q', none);
    auto all = full.snapshot();
    require(all.candidates.size() == 2 && all.candidates[0].commit == u"丁" &&
        all.candidates[1].commit == u"龘", "full charset keeps rare single char");
    tap(full, 'D', none);
    auto phrase = full.snapshot();
    require(phrase.candidates.size() == 1 && phrase.candidates[0].commit == u"龘丁",
        "full charset keeps phrase with rare char");

    Engine common(dictionary, config);
    common.cancel();
    require(common.refreshConfiguration([&] {
        Config next = config;
        next.commonCharsetOnly = true;
        return next;
    }()), "charset configuration change detected");
    tap(common, 'Q', none);
    auto filtered = common.snapshot();
    require(filtered.candidates.size() == 1 && filtered.candidates[0].commit == u"丁",
        "common charset filters rare single char");
    require(filtered.candidates[0].annotation == u"dīng 基本",
        "common charset keeps candidate annotations");
    tap(common, 'D', none);
    auto phraseCommon = common.snapshot();
    require(phraseCommon.candidates.size() == 1 && phraseCommon.candidates[0].commit == u"龘丁",
        "common charset keeps multi-char phrase");

    full.cancel();
    require(full.refreshConfiguration([&] {
        Config next = config;
        next.commonCharsetOnly = true;
        return next;
    }()), "live charset toggle detected");
    tap(full, 'Q', none);
    auto live = full.snapshot();
    require(live.candidates.size() == 1 && live.candidates[0].commit == u"丁",
        "live charset toggle filters existing lexicon");
}

void testSentenceLexiconCharsetFilter(const std::filesystem::path& directory) {
    const auto path = writeFixture(directory, prepareSentenceLexicon({
        {u"ab", {u"丁", u"龘"}},
        {u"cd", {u"龘丁"}}
    }), u"sentence-charset.tcd");
    auto dictionary = Dictionary::Open(path);
    auto full = std::make_shared<SentenceLexicon>(dictionary);
    require(!full->charsetFiltered(), "sentence lexicon starts unfiltered");
    auto fullCandidates = full->candidates(u"ab");
    require(fullCandidates.size() == 2, "sentence full charset keeps rare single char");

    auto common = full->filtered(true);
    require(common->charsetFiltered(), "sentence filtered view reports filtered state");
    auto commonCandidates = common->candidates(u"ab");
    require(commonCandidates.size() == 1 &&
        std::u16string(commonCandidates[0].text) == u"丁",
        "sentence common charset filters rare single char");
    auto phraseCandidates = common->candidates(u"cd");
    require(phraseCandidates.size() == 1 &&
        std::u16string(phraseCandidates[0].text) == u"龘丁",
        "sentence common charset keeps phrase with rare char");
    require(common->isProperCodePrefix(u"a"), "sentence filtered view keeps valid prefixes");

    SentenceDecoder decoder(common);
    auto decoded = decoder.decode(u"ab", 20, false);
    require(decoded.candidates.size() == 1 && decoded.candidates[0].text == u"丁",
        "sentence decoder uses filtered lexicon");
    auto decodedPhrase = decoder.decode(u"cd", 20, false);
    require(decodedPhrase.candidates.size() == 1 && decodedPhrase.candidates[0].text == u"龘丁",
        "sentence decoder keeps phrase with rare char");

    auto restored = common->filtered(false);
    require(!restored->charsetFiltered(), "sentence filtered view restores full charset");
    require(restored->candidates(u"ab").size() == 2,
        "sentence restored view keeps rare single char");
}

void testCompositionEditingAndSelectionSymbols(const std::filesystem::path& directory) {
    const auto path = writeFixture(directory, buildImportedLexicon(parseLexiconRows(
        u"我\two\t100\n窝\two\t90\n握\two\t80\n我们\twom\t70\n", false)), u"editing.tcd");
    auto dictionary = Dictionary::Open(path);
    Config config;
    config.defaultChinese = true;
    config.maxCodeLength = 4;
    config.pageSize = 5;
    Engine engine(dictionary, config);
    SentencePathQueries none;
    tap(engine, 'W', none);
    tap(engine, 'O', none);
    require(engine.snapshot().raw == u"wo", "composition raw before edit");
    require(engine.setCompositionRaw(u"wom"), "set composition raw");
    require(engine.snapshot().raw == u"wom", "composition raw updated");
    require(!engine.snapshot().candidates.empty(), "composition candidates rebuilt");
    require(engine.setCompositionRaw(u"wo"), "restore composition raw");
    auto second = tap(engine, 186, none);
    require(second.commit == u"窝", "semicolon selects second candidate");
    tap(engine, 'W', none);
    tap(engine, 'O', none);
    auto third = tap(engine, 222, none);
    require(third.commit == u"握", "quote selects third candidate");
    require(engine.setCompositionRaw(u"wo"), "set composition raw for cancel");
    require(engine.setCompositionRaw(u""), "empty raw cancels composition");
    require(engine.snapshot().raw.empty(), "composition cleared");
}

void testGroupedOrdinaryInput(const std::filesystem::path& directory) {
    const auto path = writeFixture(directory, buildImportedLexicon(parseLexiconRows(
        u"甲\tqe\t100\n乙\tqe\t90\n丙\tqr\t80\n丁\twe\t70\n戊\twr\t60\n", false)), u"grouped.tcd");
    auto dictionary = Dictionary::Open(path);
    Config config;
    config.defaultChinese = true;
    config.maxCodeLength = 4;
    config.pageSize = 10;
    SentencePathQueries none;
    const std::u16string groupedKeys[] = {
        u"abc", u"def", u"ghi", u"jkl", u"mno", u"pqrs", u"tuv", u"wxyz",
        u"qw", u"er", u"ty", u"ui", u"op", u"as", u"df", u"gh", u"jk",
        u"zx", u"cv", u"bn", u"we", u"rt", u"io", u"sd", u"fg", u"xc"
    };
    for (const auto& group : groupedKeys) {
        Engine groupEngine(dictionary, config);
        groupEngine.pressLetterGroup(group, none);
        const auto groupSnapshot = groupEngine.snapshot();
        require(groupSnapshot.raw.size() == 1, "grouped key writes one logical code");
        require(groupSnapshot.compositionGroups.size() == 1 &&
            groupSnapshot.compositionGroups[0] == group,
            "grouped key preserves keyboard order");
    }
    Engine engine(dictionary, config);
    engine.pressLetterGroup(u"qw", none);
    engine.pressLetterGroup(u"er", none);
    auto snapshot = engine.snapshot();
    require(snapshot.candidates.size() == 5, "grouped candidates merged");
    require(snapshot.candidates[0].commit == u"甲", "grouped original first rank");
    require(snapshot.candidates[1].commit == u"丙", "grouped later original first rank");
    require(snapshot.candidates[2].commit == u"丁", "grouped second expanded code");
    require(snapshot.candidates[3].commit == u"戊", "grouped final expanded code");
    require(snapshot.compositionGroups.size() == 2, "grouped composition groups");
    require(snapshot.compositionGroups[0] == u"qw" && snapshot.compositionGroups[1] == u"er",
        "grouped composition group values");
    Lexicon baseLexicon(dictionary);
    auto editedLexicon = baseLexicon.changed(UserChange{ChangeKind::Top, u"qr", u"乙"});
    const auto edited = editedLexicon->findGrouped(snapshot.raw);
    require(!edited.candidates.empty(), "grouped user overlay candidates");
    const auto editedCandidate = std::find_if(
        edited.candidates.begin(), edited.candidates.end(),
        [](const auto& candidate) {
            return candidate.packedValue == u"乙" && candidate.actualCode == u"qr";
        });
    require(editedCandidate != edited.candidates.end(),
        "grouped user overlay keeps candidate and actual code");
    auto committed = engine.selectCandidate(0);
    require(committed.has_value() && committed->commit == u"甲", "grouped candidate selection");

    Config mixedConfig;
    mixedConfig.defaultChinese = true;
    mixedConfig.maxCodeLength = 2;
    mixedConfig.pageSize = 10;
    mixedConfig.mixedInput = true;
    Engine mixedEngine(dictionary, mixedConfig);
    mixedEngine.pressLetterGroup(u"qw", none);
    mixedEngine.pressLetterGroup(u"er", none);
    const auto mixedSnapshot = mixedEngine.snapshot();
    require(mixedSnapshot.surface == u"[qw][er]", "grouped mixed surface is display-safe");
    require(mixedSnapshot.surface.find(static_cast<char16_t>(0xe000)) == std::u16string::npos,
        "grouped mixed surface hides private tokens");
}

void testTemporaryPinyinGroupedInput(const std::filesystem::path& directory) {
    auto imported = buildImportedLexicon(parseLexiconRows(
        u"甲\tmain\t100\n", false));
    imported.pinyin = mergeCodedLexiconRows(parseLexiconRows(
        u"对\tui\t100\n乙\twe\t90\n乌\tu\t80\n衣\ti\t70\n我\tw\t60\n鹅\te\t50\n", false).coded);
    const auto path = writeFixture(directory, imported, u"grouped-pinyin.tcd");
    auto dictionary = Dictionary::Open(path);
    Config config;
    config.defaultChinese = true;
    config.maxCodeLength = 4;
    config.pageSize = 10;
    config.reverseLookup = true;
    SentencePathQueries none;
    Engine engine(dictionary, config);

    tap(engine, 192, none);
    require(engine.snapshot().mode == Mode::Pinyin, "temporary pinyin entered");
    engine.pressLetterGroup(u"ui", none);
    auto snapshot = engine.snapshot();
    require(snapshot.raw.size() == 2, "pinyin group occupies one logical position after prefix");
    require(snapshot.compositionGroups.size() == 2 &&
        snapshot.compositionGroups[0] == u"\u00b7" && snapshot.compositionGroups[1] == u"ui",
        "pinyin group preserves keyboard label");
    require(std::any_of(snapshot.allCandidates.begin(), snapshot.allCandidates.end(),
        [](const auto& candidate) { return candidate.commit == u"乌"; }),
        "pinyin group queries pinyin section");
    engine.pressLetterGroup(u"ui", none);
    snapshot = engine.snapshot();
    const auto target = std::find_if(snapshot.allCandidates.begin(), snapshot.allCandidates.end(),
        [](const auto& candidate) { return candidate.commit == u"对"; });
    require(target != snapshot.allCandidates.end(), "pinyin grouped path finds two-letter code");
    const auto selected = engine.selectCandidate(
        static_cast<std::uint32_t>(target - snapshot.allCandidates.begin()));
    require(selected.has_value() && selected->commit == u"对", "pinyin grouped candidate commits");

    tap(engine, 192, none);
    engine.pressLetterGroup(u"we", none);
    snapshot = engine.snapshot();
    require(std::any_of(snapshot.allCandidates.begin(), snapshot.allCandidates.end(),
        [](const auto& candidate) { return candidate.commit == u"我"; }),
        "pinyin group includes first branch");
    require(std::any_of(snapshot.allCandidates.begin(), snapshot.allCandidates.end(),
        [](const auto& candidate) { return candidate.commit == u"鹅"; }),
        "pinyin group includes second branch");
    require(engine.setCompositionGroups({u"\u00b7", u"we"}),
        "pinyin grouped composition edit");
    snapshot = engine.snapshot();
    require(snapshot.mode == Mode::Pinyin && snapshot.raw.size() == 2,
        "pinyin grouped composition edit preserves mode");
    require(engine.setCompositionGroups({u"\u00b7"}),
        "empty pinyin grouped composition clears");
    require(engine.snapshot().mode == Mode::Idle, "empty pinyin groups leave temporary pinyin");
}

void testNineKeyCandidateSnapshot(const std::filesystem::path& directory) {
    // One ABC key expands to three branches. C duplicates A at every rank.
    ParsedLexiconRows rows;
    std::vector<std::u16string> expected;
    for (int rank = 0; rank < 300; ++rank) {
        const auto a = std::u16string(1, static_cast<char16_t>(0x4e00 + 2 * rank));
        const auto b = std::u16string(1, static_cast<char16_t>(0x4e01 + 2 * rank));
        rows.coded.push_back({u"a", a, 300 - rank});
        rows.coded.push_back({u"b", b, 300 - rank});
        rows.coded.push_back({u"c", a, 300 - rank});
        expected.push_back(a);
        expected.push_back(b);
    }
    auto imported = buildImportedLexicon(rows);
    imported.pinyin = mergeCodedLexiconRows(rows.coded);
    auto dictionary = Dictionary::Open(writeFixture(directory, imported, u"nine-key-snapshot.tcd"));
    const Lexicon lexicon(dictionary);
    const std::u16string key(1, groupedCodeTokenFor(u"abc"));
    for (const auto section : {Section::Pinyin, Section::Main}) {
        const auto merged = lexicon.findGrouped(section, key);
        require(merged.count == expected.size(), "nine-key merged count");
        for (std::size_t i = 0; i < merged.count; ++i) {
            const auto& item = merged.candidates[i];
            require(item.actualCode == (i % 2 ? u"b" : u"a") && item.originalRank == i / 2 + 1,
                "nine-key duplicate keeps first code and rank");
        }
    }
    Config config;
    config.defaultChinese = true;
    config.reverseLookup = true;
    config.pageSize = 7;
    SentencePathQueries none;
    for (bool pinyin : {true, false}) {
        Engine engine(dictionary, config);
        if (pinyin) tap(engine, 192, none);
        engine.pressLetterGroup(u"abc", none);
        engine.setPage(999);
        const auto start = std::chrono::steady_clock::now();
        const auto view = engine.snapshot();
        const auto elapsed = std::chrono::steady_clock::now() - start;
        std::cout << "ABC snapshot " << (pinyin ? "pinyin" : "ordinary") << ": "
                  << std::chrono::duration_cast<std::chrono::microseconds>(elapsed).count() << " us" << std::endl;
        require(view.total == expected.size() && view.allCandidates.size() == expected.size(),
            "nine-key full list deduplicated without truncation");
        for (std::size_t i = 0; i < expected.size(); ++i)
            require(view.allCandidates[i].commit == expected[i], "nine-key rank and branch order");
        require(view.page == 85 && view.candidates.size() == 5, "nine-key last page clamped");
        for (std::size_t i = 0; i < view.candidates.size(); ++i) {
            const auto& full = view.allCandidates[595 + i];
            const auto& page = view.candidates[i];
            require(page.display == full.display && page.commit == full.commit && page.annotation == full.annotation,
                "nine-key page matches full list");
        }
        // A generous hang guard, not a device latency target.
        require(elapsed < std::chrono::seconds(1), "nine-key snapshot stalled");
        const auto selected = engine.selectCandidate(599);
        require(selected && selected->commit == expected.back(), "nine-key last absolute selection");
    }
}

struct LayoutReplayRecord {
    int step = 0;
    int expandedStates = 0;
    int candidateCount = 0;
    int boundaryCount = 0;
    int committedRaw = 0;
    int commitLength = 0;
    std::u16string firstCandidate;
};

struct LayoutReplayResult {
    std::vector<LayoutReplayRecord> records;
    std::uint64_t digest = 14695981039346656037ull;
};

void appendDigest(std::uint64_t& digest, std::u16string_view text) {
    for (const auto code : text) {
        digest ^= code;
        digest *= 1099511628211ull;
    }
    digest ^= 0xffff;
    digest *= 1099511628211ull;
}

void appendDigest(std::uint64_t& digest, std::uint64_t value) {
    for (int shift = 0; shift < 64; shift += 8) {
        digest ^= (value >> shift) & 0xff;
        digest *= 1099511628211ull;
    }
}

std::u16string replayLogicalRaw(const std::vector<std::u16string>& groups) {
    std::u16string raw;
    for (const auto& group : groups) {
        const auto normalized = normalizedGroupedLetters(group);
        const auto token = normalized.size() == 1
            ? normalized.front()
            : groupedCodeTokenFor(normalized);
        require(token != 0, "replay group token");
        raw.push_back(token);
    }
    return raw;
}

LayoutReplayResult replayLayout(
    const std::filesystem::path& directory,
    int layout,
    const std::vector<std::u16string>& groups,
    bool reverseCandidates) {
    std::vector<ImportedLexiconEntry> entries;
    std::u16string firstText;
    std::u16string secondText;
    std::u16string actualCode;
    for (std::size_t index = 0; index < groups.size(); ++index) {
        const auto letters = normalizedGroupedLetters(groups[index]);
        require(!letters.empty(), "replay group letters");
        actualCode.push_back(letters.front());
        firstText.push_back(static_cast<char16_t>(0x4e00 + index * 2));
        secondText.push_back(static_cast<char16_t>(0x4e01 + index * 2));
        entries.push_back({
            actualCode,
            reverseCandidates
                ? std::vector<std::u16string>{secondText, firstText}
                : std::vector<std::u16string>{firstText, secondText}
        });
    }
    const auto path = writeFixture(
        directory,
        prepareSentenceLexicon(entries),
        u"layout-" + std::u16string(1, static_cast<char16_t>(u'0' + layout / 10)) +
            std::u16string(1, static_cast<char16_t>(u'0' + layout % 10)) +
            (reverseCandidates ? u"-b.tcd" : u"-a.tcd"));
    auto lexicon = std::make_shared<SentenceLexicon>(Dictionary::Open(path));
    const auto raw = replayLogicalRaw(groups);

    SentenceDecoder directDecoder(lexicon);
    std::u16string prefix;
    LayoutReplayResult result;
    for (std::size_t index = 0; index < groups.size(); ++index) {
        prefix.push_back(raw[index]);
        const auto decoded = directDecoder.decode(prefix, 20, true);
        require(!decoded.candidates.empty(), "layout replay candidates");
        const auto& first = decoded.candidates.front();
        require(static_cast<int>(first.text.size()) == static_cast<int>(index + 1),
            "layout replay candidate length");
        require(first.boundary != nullptr, "layout replay first boundary");
        int boundaryCount = 0;
        int previousRawLength = static_cast<int>(index + 1);
        for (auto boundary = first.boundary; boundary; boundary = boundary->previous) {
            ++boundaryCount;
            require(!boundary->actualCode.empty(), "layout replay actual-code boundary");
            require(boundary->rawLength > 0 && boundary->rawLength <= previousRawLength,
                "layout replay boundary raw positions are ordered");
            previousRawLength = boundary->rawLength;
            require(std::none_of(boundary->actualCode.begin(), boundary->actualCode.end(),
                [](char16_t code) { return groupedCodeToken(code); }),
                "layout replay learning code has no private grouped token");
        }
        require(first.boundary->rawLength == static_cast<int>(index + 1),
            "layout replay boundary ends at the current logical key");
        std::set<std::u16string> unique;
        for (const auto& candidate : decoded.candidates) {
            require(unique.insert(candidate.text).second, "layout replay candidate order is unique");
        }

        LayoutReplayRecord record;
        record.step = static_cast<int>(index + 1);
        record.expandedStates = decoded.expandedStates;
        record.candidateCount = static_cast<int>(decoded.candidates.size());
        record.boundaryCount = boundaryCount;
        record.firstCandidate = first.text;
        result.records.push_back(record);
        appendDigest(result.digest, static_cast<std::uint64_t>(record.step));
        appendDigest(result.digest, static_cast<std::uint64_t>(record.expandedStates));
        appendDigest(result.digest, static_cast<std::uint64_t>(record.candidateCount));
        for (const auto& candidate : decoded.candidates) {
            appendDigest(result.digest, candidate.text);
        }
        for (auto boundary = first.boundary; boundary; boundary = boundary->previous) {
            appendDigest(result.digest, boundary->actualCode);
        }
    }

    SentenceLearningEvent learned;
    learned.id = "layout-replay";
    learned.time = 1;
    learned.mode = u"layout-replay";
    learned.code = actualCode.substr(0, 1);
    learned.text = firstText.substr(0, 1);
    learned.levels = 1;
    directDecoder.setLearning(
        SentenceLearningSnapshot::build({learned}), u"layout-replay");
    const auto learnedResult = directDecoder.decode(raw.substr(0, 1), 20, true);
    require(learnedResult.learningAffected, "layout replay learning boundary is exercised");
    require(std::any_of(learnedResult.candidates.begin(), learnedResult.candidates.end(),
        [&](const auto& candidate) { return candidate.text == firstText.substr(0, 1); }),
        "layout replay learned prefix remains available");

    Engine engine(Dictionary::Open(path));
    engine.enableSentenceInput(true, 1, true, 0);
    SentenceDecoder engineDecoder(lexicon);
    SentencePathQueries queries;
    queries.complete = [&](auto value, auto required, auto excluded, bool grouped,
                           const SentenceLockedPrefix* locked) {
        return engineDecoder.hasCompleteCandidate(value, required, excluded, grouped, locked);
    };
    queries.properPrefix = [&](auto value) {
        return engineDecoder.isProperCodePrefix(value);
    };
    queries.competingBoundaryEnd = [&](auto value, int start, int end, int minimumLength) {
        return engineDecoder.competingBoundaryEnd(value, start, end, minimumLength);
    };
    int committedRaw = 0;
    for (std::size_t index = 0; index < groups.size(); ++index) {
        const auto keyResult = engine.pressLetterGroup(groups[index], queries);
        if (auto ticket = engine.sentenceRequest()) {
            engine.applySentenceResult(*ticket, engineDecoder.decode(
                ticket->raw, 20, true, ticket->requiredPrefix, ticket->lockedPrefix));
            committedRaw = ticket->committedRaw;
        }
        result.records[index].committedRaw = committedRaw;
        result.records[index].commitLength = static_cast<int>(keyResult.commit.size());
        appendDigest(result.digest, static_cast<std::uint64_t>(committedRaw));
        appendDigest(result.digest, static_cast<std::uint64_t>(keyResult.commit.size()));
    }
    return result;
}

void testLayoutPerformanceReplay(const std::filesystem::path& directory) {
    const std::vector<std::vector<std::u16string>> layouts = {
        {u"abc", u"def", u"ghi", u"jkl", u"mno", u"pqrs", u"tuv", u"wxyz",
            u"abc", u"def", u"ghi", u"jkl", u"mno", u"pqrs"},
        {u"qw", u"er", u"ty", u"ui", u"op", u"as", u"df", u"gh", u"jk",
            u"zx", u"cv", u"bn", u"m", u"bn"},
        {u"q", u"we", u"rt", u"y", u"u", u"io", u"p", u"a", u"sd",
            u"fg", u"h", u"jk", u"l", u"z", u"xc", u"v", u"bn", u"m"},
        {u"q", u"w", u"e", u"r", u"t", u"y", u"u", u"i", u"o", u"p",
            u"a", u"s", u"d", u"f", u"g", u"h", u"j", u"k", u"l", u"z",
            u"x", u"c", u"v", u"b", u"n", u"m",
            u"q", u"w", u"e", u"r", u"t", u"y", u"u", u"i", u"o", u"p",
            u"a", u"s", u"d", u"f", u"g", u"h", u"j", u"k", u"l", u"z",
            u"x", u"c", u"v", u"b", u"n", u"m"}
    };
    const int layoutNumbers[] = {9, 14, 18, 26};
    for (std::size_t layoutIndex = 0; layoutIndex < layouts.size(); ++layoutIndex) {
        for (const bool reverse : {false, true}) {
            const auto first = replayLayout(
                directory, layoutNumbers[layoutIndex], layouts[layoutIndex], reverse);
            const auto second = replayLayout(
                directory, layoutNumbers[layoutIndex], layouts[layoutIndex], reverse);
            require(first.digest == second.digest, "layout replay deterministic");
            std::cout << "layout replay " << layoutNumbers[layoutIndex]
                      << (reverse ? " fixture-b" : " fixture-a")
                      << " keys=" << first.records.size()
                      << " digest=" << first.digest << '\n';
            for (const auto& record : first.records) {
                std::cout << "  key=" << record.step
                          << " expanded=" << record.expandedStates
                          << " candidates=" << record.candidateCount
                          << " first_size=" << record.firstCandidate.size()
                          << " boundaries=" << record.boundaryCount
                          << " committed_raw=" << record.committedRaw
                          << " commit_size=" << record.commitLength << '\n';
            }
        }
    }
}

void testGroupedSentenceInput(const std::filesystem::path& directory) {
    const auto path = writeFixture(directory, prepareSentenceLexicon({
        {u"qe", {u"甲"}},
        {u"qr", {u"乙"}},
        {u"we", {u"丙"}},
        {u"wr", {u"丁"}}
    }), u"grouped-sentence.tcd");
    auto dictionary = Dictionary::Open(path);
    auto lexicon = std::make_shared<SentenceLexicon>(dictionary);
    const auto groupedKey = std::u16string(1, groupedCodeTokenFor(u"qw")) +
        std::u16string(1, groupedCodeTokenFor(u"er"));
    const auto directCandidates = lexicon->candidateView(groupedKey);
    std::cout << "grouped lexicon count " << directCandidates->size() << "\n";
    SentenceDecoder decoder(lexicon);
    Engine engine(dictionary);
    engine.enableSentenceInput(true, 1);
    SentencePathQueries queries;
    queries.complete = [&](auto raw, auto prefix, auto excluded, bool grouped,
                           const SentenceLockedPrefix* locked) {
        return decoder.hasCompleteCandidate(raw, prefix, excluded, grouped, locked);
    };
    queries.properPrefix = [&](auto raw) {
        return decoder.isProperCodePrefix(raw);
    };
    queries.competingBoundaryEnd = [&](auto raw, int start, int end, int minimumLength) {
        return decoder.competingBoundaryEnd(raw, start, end, minimumLength);
    };
    engine.pressLetterGroup(u"qw", queries);
    engine.pressLetterGroup(u"er", queries);
    const auto ticket = engine.sentenceRequest();
    require(ticket.has_value(), "grouped sentence request");
    require(engine.applySentenceResult(*ticket, decoder.decode(
        ticket->raw, 20, false, ticket->requiredPrefix, ticket->lockedPrefix)),
        "grouped sentence decode applied");
    const auto snapshot = engine.snapshot();
    std::cout << "grouped sentence count " << snapshot.candidates.size() << " raw size " << snapshot.raw.size() << " ticket raw size " << ticket->raw.size() << "\n";
    require(snapshot.candidates.size() >= 2, "grouped sentence candidates present");
    const auto visible = snapshot.surface;
    require(visible.find(u"[qw]") != std::u16string_view::npos, "grouped sentence display");

    SentenceLearningEvent event;
    event.id = "grouped-learning";
    event.time = 1;
    event.mode = u"grouped-test";
    event.code = u"qe";
    event.text = u"甲";
    event.levels = 1;
    decoder.setLearning(SentenceLearningSnapshot::build({event}), u"grouped-test");
    const auto learned = decoder.decode(
        ticket->raw, 20, false, ticket->requiredPrefix, ticket->lockedPrefix);
    require(learned.learningAffected, "grouped learning uses expanded candidate code");
    const auto learnedCandidate = std::find_if(
        learned.candidates.begin(), learned.candidates.end(),
        [](const auto& candidate) { return candidate.text == u"甲"; });
    require(learnedCandidate != learned.candidates.end() && learnedCandidate->boundary,
        "grouped learned candidate boundary");
    require(learnedCandidate->boundary->actualCode == u"qe",
        "grouped boundary keeps expanded actual code");
}

void testGroupedSentenceSearch(const std::filesystem::path& directory) {
    const auto file = writeFixture(directory, prepareSentenceLexicon({
        {u"qet", {u"甲", u"乙", u"丙", u"丁"}},
        {u"wet", {u"戊", u"己", u"庚", u"辛"}}
    }), u"grouped-search.tcd");
    auto lexicon = std::make_shared<SentenceLexicon>(Dictionary::Open(file));
    SentenceDecoder decoder(lexicon);
    const std::u16string exact = u"qetqetqetqet";
    const auto original = decoder.decode(exact, 20, true);
    require(original.confidencePool().size() == 256, "exact sentence uses full beam");
    const auto grouped = exact + groupedCodeTokenFor(u"qw") + u"et";
    decoder.decode(exact + groupedCodeTokenFor(u"qw"), 20, true);
    const auto result = decoder.decode(grouped, 20, true);
    require(result.candidates.size() == 20 && result.confidencePool().size() == 64,
        "grouped search bounded independently of menu");
    require(result.earlyCommitEvidence.confidenceTruncated, "grouped pruning reported to auto commit");
    const auto full = decoder.decodeFull(grouped, 20, true);
    require(full.confidencePool().size() == 64 && full.candidates.size() == result.candidates.size(),
        "full and incremental grouped search use same beam");
    for (std::size_t i = 0; i < full.candidates.size(); ++i)
        require(full.candidates[i].text == result.candidates[i].text, "grouped incremental order");
    const auto restored = decoder.decode(exact, 20, true);
    require(restored.confidencePool().size() == original.confidencePool().size() &&
        !restored.earlyCommitEvidence.confidenceTruncated, "removing last group restores exact beam");

    SentenceLearningEvent event;
    event.id = "two-edges";
    event.time = 1;
    event.mode = u"grouped-test";
    // Use the same expanded boundary code that a real correction records.
    const auto first = std::u16string(1, groupedCodeTokenFor(u"qw")) + u"et";
    const auto choices = lexicon->candidateView(first);
    const auto chosen = std::find_if(choices->begin(), choices->end(),
        [](const auto& item) { return item.text == u"戊"; });
    require(chosen != choices->end() && !chosen->actualCode.empty() && chosen->actualCode.front() == u'w', "expanded learning branch");
    event.code = chosen->actualCode + u"qet";
    event.text = u"戊甲";
    event.levels = 1;
    decoder.setLearning(SentenceLearningSnapshot::build({event}), event.mode);
    const auto partial = decoder.decode(first);
    require(partial.learningAffected, "incomplete learned code keeps its prefix hint");
    const auto learned = decoder.decode(first + u"qet");
    require(std::any_of(learned.candidates.begin(), learned.candidates.end(), [](const auto& candidate) {
        return candidate.text == u"戊甲" && candidate.learningScore > 0;
    }), "multi-edge learning preserves expanded code order");
}

void testSentenceIncrementalDecode(const std::filesystem::path& directory) {
    const auto file = writeFixture(directory, prepareSentenceLexicon({
        {u"qet", {u"甲", u"乙", u"丙", u"丁"}},
        {u"wet", {u"戊", u"己", u"庚", u"辛"}}
    }), u"incremental-sentence.tcd");
    auto lexicon = std::make_shared<SentenceLexicon>(Dictionary::Open(file));
    SentenceDecoder decoder(lexicon);
    const auto requireSameDecode = [](const SentenceDecodeResult& actual,
                                      const SentenceDecodeResult& full,
                                      const char* label) {
        require(actual.candidates.size() == full.candidates.size(), label);
        require(actual.confidencePool().size() == full.confidencePool().size(), label);
        require(actual.earlyCommitEvidence.proposal == full.earlyCommitEvidence.proposal &&
            actual.earlyCommitEvidence.proposalShare == full.earlyCommitEvidence.proposalShare,
            label);
        for (std::size_t i = 0; i < full.candidates.size(); ++i) {
            const auto& a = actual.candidates[i];
            const auto& b = full.candidates[i];
            require(a.text == b.text && a.segmentedCode == b.segmentedCode &&
                a.finalScore == b.finalScore, label);
            require(static_cast<bool>(a.boundary) == static_cast<bool>(b.boundary), label);
            if (a.boundary && b.boundary) {
                require(a.boundary->textLength == b.boundary->textLength &&
                    a.boundary->rawLength == b.boundary->rawLength, label);
            }
        }
        for (std::size_t i = 0; i < full.confidencePool().size(); ++i) {
            require(actual.confidencePool()[i].text == full.confidencePool()[i].text, label);
        }
    };

    const auto initial = decoder.decode(u"qetqet", 20, true);
    const auto initialStats = decoder.cacheStats();
    require(initialStats.lastPath == SentenceDecodeCachePath::FullRebuild &&
        initialStats.lastReason == SentenceDecodeRebuildReason::NoPrevious,
        "first incremental decode reports a full rebuild");

    const auto appended = decoder.decode(u"qetqetwet", 20, true);
    const auto appendStats = decoder.cacheStats();
    require(appendStats.lastPath == SentenceDecodeCachePath::AppendReuse &&
        appendStats.appendReuse == 1, "appended code reuses the lattice");
    requireSameDecode(appended, decoder.decodeFull(u"qetqetwet", 20, true),
        "append reuse matches full decode");

    const auto backed = decoder.decode(u"qetqet", 20, true);
    const auto backStats = decoder.cacheStats();
    require(backStats.lastPath == SentenceDecodeCachePath::BackspaceReuse &&
        backStats.backspaceReuse == 1, "backspace reuses the lattice");
    requireSameDecode(backed, decoder.decodeFull(u"qetqet", 20, true),
        "backspace reuse matches full decode");

    const auto middle = decoder.decode(u"qetwet", 20, true);
    const auto middleStats = decoder.cacheStats();
    require(middleStats.lastPath == SentenceDecodeCachePath::FullRebuild &&
        middleStats.lastReason == SentenceDecodeRebuildReason::MiddleEdit &&
        middleStats.middleEditRebuild == 1, "middle edit records its rebuild reason");
    requireSameDecode(middle, decoder.decodeFull(u"qetwet", 20, true),
        "middle edit rebuild matches full decode");

    const auto repeated = decoder.decode(u"qetwet", 20, true);
    const auto repeatedStats = decoder.cacheStats();
    require(repeatedStats.lastPath == SentenceDecodeCachePath::ExactHit &&
        repeatedStats.exactHits == 1 && repeated.expandedStates == 0,
        "identical decode reuses the published result");
    (void)initial;
}

void testFivegramScoreCache(const std::filesystem::path& directory) {
    std::vector<std::string> tokens;
    const auto file = writeEmptyFivegram(directory, tokens);
    const auto model = SentenceFivegram::Open(file);
    require(static_cast<bool>(model), "fivegram fixture opens");
    const auto text = [&](std::uint16_t id) {
        std::u16string value;
        for (const auto ch : tokens[id]) value.push_back(static_cast<char16_t>(ch));
        return value;
    };
    const auto target = text(3);

    auto firstHistory = model->beginHistory();
    const auto firstScore = model->step(firstHistory, target);
    auto repeatedHistory = model->beginHistory();
    const auto repeatedScore = model->step(repeatedHistory, target);
    require(firstScore == repeatedScore, "cached fivegram score matches the first query");
    auto stats = model->cacheStats();
    require(stats.scoreHits >= 1 && stats.scoreMisses >= 1 &&
        stats.tokenHits >= 1 && stats.tokenMisses >= 1,
        "fivegram cache reports hits and misses");

    SentenceLmHistory lastHistory;
    lastHistory.count = 4;
    double lastScore = 0;
    for (int sample = 0; sample < 9000; ++sample) {
        auto value = sample;
        SentenceLmHistory history;
        history.count = 4;
        for (int position = 0; position < 4; ++position) {
            history.tokens[position] = static_cast<std::uint32_t>(3 + value % 61);
            value /= 61;
        }
        const auto keyHistory = history;
        lastScore = model->step(history, target);
        if (sample == 8999) lastHistory = keyHistory;
    }
    stats = model->cacheStats();
    require(stats.scoreEvictions >= 1 && stats.scoreSize <= 8192,
        "fivegram score cache stays bounded with batch eviction");
    auto recomputed = lastHistory;
    require(model->step(recomputed, target) == lastScore,
        "score is identical after cache eviction");
}

void testSentenceLongMemoryControl(const std::filesystem::path& directory) {
    const auto file = writeFixture(directory, prepareSentenceLexicon({
        {u"qet", {u"甲", u"乙", u"丙", u"丁"}}
    }), u"long-memory-sentence.tcd");
    auto lexicon = std::make_shared<SentenceLexicon>(Dictionary::Open(file));
    SentenceDecoderOptions options;
    options.beamWidth = 64;
    SentenceDecoder decoder(lexicon, {}, options);
    const auto repeated = [](int count) {
        std::u16string raw;
        for (int index = 0; index < count; ++index) raw += u"qet";
        return raw;
    };

    const auto shortRaw = repeated(34);
    decoder.decode(shortRaw, 20, true);
    const auto shortPeak = decoder.memoryStatus();
    require(shortPeak.peakPositions > 0 && shortPeak.peakBoundaryNodes > 0,
        "100-key decode records peak memory");
    decoder.retainCommittedHistory(shortRaw, 96);
    const auto shortRetained = decoder.memoryStatus();
    require(shortRetained.discardedPositions > 0 &&
        shortRetained.positions < shortRaw.size(),
        "100-key committed history is discarded");

    const auto longRaw = repeated(100);
    decoder.decode(longRaw, 20, true);
    const auto longPeak = decoder.memoryStatus();
    require(longPeak.peakPositions >= longRaw.size() / 2 &&
        longPeak.peakBoundaryNodes > shortPeak.peakBoundaryNodes,
        "300-key decode records bounded peak growth");
    decoder.retainCommittedHistory(longRaw, 288);
    const auto retained = decoder.memoryStatus();
    require(retained.discardedPositions > shortRetained.discardedPositions &&
        retained.positions < longRaw.size(),
        "300-key committed history is discarded");

    const auto shortened = longRaw.substr(0, 240);
    const auto incremental = decoder.decode(shortened, 20, true);
    const auto full = decoder.decodeFull(shortened, 20, true);
    require(incremental.candidates.size() == full.candidates.size() &&
        incremental.confidencePool().size() == full.confidencePool().size(),
        "long backspace keeps candidate counts");
    for (std::size_t index = 0; index < full.candidates.size(); ++index) {
        require(incremental.candidates[index].text == full.candidates[index].text,
            "long backspace keeps candidate order");
        require(static_cast<bool>(incremental.candidates[index].boundary) ==
            static_cast<bool>(full.candidates[index].boundary),
            "long backspace keeps boundaries");
    }
    decoder.resetDecodeCache();
    const auto cleared = decoder.memoryStatus();
    require(cleared.positions == 0 && cleared.states == 0 && cleared.boundaryNodes == 0,
        "clearing the decode cache releases history");
}

void testSentenceSearchWidthComparison(const std::filesystem::path& directory) {
    const auto file = writeFixture(directory, prepareSentenceLexicon({
        {u"qet", {u"甲", u"乙", u"丙", u"丁"}},
        {u"wet", {u"戊", u"己", u"庚", u"辛"}}
    }), u"search-width.tcd");
    auto lexicon = std::make_shared<SentenceLexicon>(Dictionary::Open(file));
    std::u16string raw;
    for (int index = 0; index < 8; ++index) {
        raw.push_back(groupedCodeTokenFor(u"qw"));
        raw.push_back(groupedCodeTokenFor(u"er"));
        raw.push_back(groupedCodeTokenFor(u"ty"));
    }
    struct Measurement {
        int width = 0;
        std::int64_t micros = 0;
        std::size_t states = 0;
        std::size_t boundaries = 0;
        std::size_t candidates = 0;
        std::u16string first;
    };
    const auto measure = [&](int width) {
        SentenceDecoderOptions options;
        options.beamWidth = width;
        SentenceDecoder decoder(lexicon, {}, options);
        const auto start = std::chrono::steady_clock::now();
        const auto result = decoder.decode(raw, 20, true);
        const auto elapsed = std::chrono::duration_cast<std::chrono::microseconds>(
            std::chrono::steady_clock::now() - start).count();
        const auto memory = decoder.memoryStatus();
        Measurement measurement;
        measurement.width = width;
        measurement.micros = elapsed;
        measurement.states = memory.peakStates;
        measurement.boundaries = memory.peakBoundaryNodes;
        measurement.candidates = result.candidates.size();
        if (!result.candidates.empty()) {
            measurement.first = result.candidates.front().text;
        }
        std::cout << "search width " << width << ": " << elapsed << " us, "
            << memory.peakStates << " states, " << memory.peakBoundaryNodes
            << " boundaries, " << result.candidates.size() << " candidates\n";
        return std::make_pair(measurement, result.candidates);
    };
    const auto fixed = measure(64);
    const auto expanded = measure(128);
    const auto wide = measure(256);
    const auto baseline = measure(2000);
    require(fixed.first.candidates == baseline.first.candidates &&
        fixed.first.first == baseline.first.first,
        "fixed grouped width keeps the baseline candidate count and first choice");
    require(expanded.first.candidates == baseline.first.candidates &&
        wide.first.candidates == baseline.first.candidates,
        "larger grouped widths keep the baseline candidate count");
    const auto stablePrefix = [&](const std::vector<SentenceCandidate>& candidates) {
        const auto count = std::min<std::size_t>(5, candidates.size());
        for (std::size_t index = 0; index < count; ++index) {
            if (candidates[index].text != baseline.second[index].text) return false;
        }
        return true;
    };
    require(stablePrefix(fixed.second), "fixed grouped width keeps the baseline top five");
    require(fixed.first.states <= wide.first.states,
        "fixed grouped width uses no more states than 256");
    require(expanded.first.first == fixed.first.first,
        "128 width shows no first-choice gain over the fixed width");
}

void testGroupedLearningDiffUsesExpandedCode() {
    const std::u16string groupedRaw = std::u16string(1, groupedCodeTokenFor(u"qw")) +
        std::u16string(1, groupedCodeTokenFor(u"er"));
    const std::vector<SentenceLearningBoundary> before = {
        {2, 1, u"qe"}
    };
    const std::vector<SentenceLearningBoundary> selected = {
        {2, 1, u"qr"}
    };
    const auto events = sentenceLearningDiff(
        groupedRaw, u"甲", u"乙", before, selected, 0);
    require(events.size() == 1, "grouped learning diff event");
    require(events[0].code == u"qr", "grouped learning diff uses selected actual code");
}

void testSentenceSessionAndStaleGeneration(const std::filesystem::path& directory) {
    const auto path = writeFixture(directory, prepareSentenceLexicon({
        {u"ab", {u"甲", u"乙乙"}},
        {u"cd", {u"丙"}},
        {u"ef", {u"丁"}},
        {u"cdef", {u"戊"}},
        {u"abcd", {u"己"}}
    }), u"sentence.tcd");
    auto dictionary = Dictionary::Open(path);
    auto lexicon = std::make_shared<SentenceLexicon>(dictionary);
    SentenceDecoder decoder(lexicon);
    Engine engine(dictionary);
    engine.enableSentenceInput(true, 1);
    SentencePathQueries queries;
    queries.complete = [&](auto raw, auto prefix, auto excluded, bool grouped,
                           const SentenceLockedPrefix* locked) {
        return decoder.hasCompleteCandidate(raw, prefix, excluded, grouped, locked);
    };
    queries.properPrefix = [&](auto raw) {
        return decoder.isProperCodePrefix(raw);
    };
    auto decode = [&]() {
        if (auto ticket = engine.sentenceRequest()) {
            engine.applySentenceResult(*ticket, decoder.decode(
                ticket->raw, 20, false, ticket->requiredPrefix, ticket->lockedPrefix));
        }
    };
    auto type = [&](std::u16string_view raw) {
        std::u16string output;
        for (auto code : raw) {
            auto event = KeyEvent{};
            event.vk = code - u'a' + 'A';
            auto result = engine.process(event, queries);
            if (result.awaitSentenceDecode) {
                decode();
                result = engine.process(event, queries);
            }
            require(!result.awaitSentenceDecode, "sentence path should be ready");
            event.down = false;
            engine.process(event, queries);
            output += result.commit;
        }
        return output;
    };
    type(u"ab");
    decode();
    auto snapshot = engine.snapshot();
    require(!snapshot.candidates.empty(), "sentence candidates present");
    require(snapshot.candidates.size() >= 2, "sentence fixture provides paging candidates");
    const auto pageOnlySnapshot = engine.snapshot(true);
    require(pageOnlySnapshot.allCandidates.empty() &&
        pageOnlySnapshot.candidates.size() == snapshot.candidates.size() &&
        pageOnlySnapshot.total == snapshot.total,
        "sentence page-only snapshot keeps only the current page");
    const int initialSelection = snapshot.selectedCandidate;
    auto next = tap(engine, 187, queries);
    require(next.handled && next.commit.empty(), "equals pages sentence candidates");
    auto paged = engine.snapshot();
    require(paged.raw == u"ab" && paged.selectedCandidate != initialSelection,
        "equals changes sentence selection");
    auto previous = tap(engine, 189, queries);
    require(previous.handled && previous.commit.empty(), "minus pages sentence candidates");
    require(engine.snapshot().selectedCandidate == initialSelection,
        "minus restores previous sentence selection");
    auto first = engine.sentenceRequest();
    require(first.has_value(), "sentence request snapshot available");
    auto stale = decoder.decode(first->raw, 20, false, first->requiredPrefix, first->lockedPrefix);
    tap(engine, 9, queries);
    const auto staleAccepted = engine.applySentenceResult(*first, stale);
    require(!staleAccepted || engine.snapshot().raw == first->raw, "stale generation must not overwrite newer state");
    auto completed = tap(engine, 32, queries);
    require(!completed.commit.empty(), "space commits sentence candidate");
}

void testSentenceTicketLifecycle(const std::filesystem::path& directory) {
    auto resultFor = [](std::u16string text, int boundaryRaw = 0, int boundaryText = 0) {
        SentenceDecodeResult result;
        SentenceCandidate candidate;
        candidate.text = std::move(text);
        if (boundaryRaw > 0) {
            auto boundary = std::make_shared<SentencePathBoundary>();
            boundary->rawLength = boundaryRaw;
            boundary->textLength = boundaryText;
            candidate.boundary = std::move(boundary);
        }
        result.candidates.push_back(std::move(candidate));
        return result;
    };

    SentenceSession session;
    session.start(u"a", 11);
    const auto firstA = session.request();
    require(firstA.has_value(), "ticket lifecycle first A request");
    session.append(u'b');
    const auto ab = session.request();
    require(ab.has_value(), "ticket lifecycle AB request");
    session.backspace();
    const auto secondA = session.request();
    require(secondA.has_value() && secondA->raw == u"a", "ticket lifecycle returns to A");
    require(firstA->generation != secondA->generation, "same raw has a new generation");

    require(!session.apply(*ab, resultFor(u"旧AB")), "AB result is stale after returning to A");
    require(!session.apply(*firstA, resultFor(u"旧A")), "old A result is stale after A-AB-A");
    require(session.apply(*secondA, resultFor(u"新A")), "latest A result applies");
    require(session.candidateText(0) == u"新A", "latest candidate is visible");
    require(!session.apply(*ab, resultFor(u"迟到AB")), "late AB result cannot replace new A");
    require(!session.apply(*firstA, resultFor(u"迟到A1")), "late first A result cannot replace new A");
    require(!session.apply(*secondA, resultFor(u"重复A")), "duplicate current result is ignored");
    require(session.candidateText(0) == u"新A", "reversed results do not mutate candidates");

    session.clear();
    session.start(u"a", 11);
    const auto afterClear = session.request();
    require(afterClear.has_value(), "ticket after clear and restart");
    require(!session.apply(*secondA, resultFor(u"清空前")), "clear/restart rejects old same-code result");
    require(session.apply(*afterClear, resultFor(u"清空后")), "clear/restart result applies");

    const auto beforeEdit = afterClear;
    session.append(u'b');
    require(!session.apply(*beforeEdit, resultFor(u"改码前")), "edit rejects previous result");
    require(session.candidateText(0).empty(), "edited generation hides stale candidates");

    session.start(u"ab", 11);
    const auto beforeLock = session.request();
    require(beforeLock.has_value(), "ticket before locked prefix");
    require(session.apply(*beforeLock, resultFor(u"甲", 2, 1)), "locked-prefix source result applies");
    const auto withResult = session.request();
    require(withResult.has_value(), "ticket after result");
    session.moveSelection(0, 1, true);
    session.appendAutomatic(u'c', false, 0, {});
    const auto afterLock = session.request();
    require(afterLock.has_value() && afterLock->lockedPrefix != nullptr,
        "confirmation creates a locked prefix");
    require(!session.apply(*withResult, resultFor(u"旧锁定")), "old result rejected after lock change");
    require(session.apply(*afterLock, resultFor(u"锁定后")), "locked-prefix generation accepts only latest result");

    session.start(u"a", 11);
    const auto beforeFocus = session.request();
    require(beforeFocus.has_value(), "ticket before focus change");
    session.beginInputSession();
    const auto afterFocus = session.request();
    require(afterFocus.has_value(), "ticket after focus change");
    require(beforeFocus->session != afterFocus->session, "focus change creates a new input-session identity");
    require(!session.apply(*beforeFocus, resultFor(u"旧焦点")), "old-focus result is rejected");
    require(session.apply(*afterFocus, resultFor(u"新焦点")), "new-focus result applies");

    const auto beforeResources = afterFocus;
    session.changeResources(12);
    require(session.request().has_value() &&
        session.request()->resources == 12, "resource revision advances");
    require(!session.apply(*beforeResources, resultFor(u"旧模型")), "old model-resource result is rejected");
    require(session.apply(*session.request(), resultFor(u"新模型")), "new model-resource result applies");

    const auto path = writeFixture(directory, prepareSentenceLexicon({
        {u"a", {u"甲", u"乙"}},
        {u"ab", {u"丙"}}
    }), u"sentence-ticket-lifecycle.tcd");
    auto dictionary = Dictionary::Open(path);
    auto firstLexicon = std::make_shared<Lexicon>(dictionary);
    auto secondLexicon = std::make_shared<Lexicon>(dictionary);
    Engine engine(firstLexicon);
    engine.enableSentenceInput(true, 21);
    tap(engine, 'A', {});
    const auto beforeFocusEngine = engine.sentenceRequest();
    require(beforeFocusEngine.has_value(), "engine ticket before focus");
    engine.focusChanged();
    require(!engine.applySentenceResult(*beforeFocusEngine, resultFor(u"旧引擎焦点")),
        "engine focus change rejects old ticket");
    const auto afterFocusEngine = engine.sentenceRequest();
    require(afterFocusEngine.has_value(), "engine ticket after focus");
    require(engine.applySentenceResult(*afterFocusEngine, resultFor(u"新引擎焦点")),
        "engine focus change accepts current ticket");

    const auto beforeSchema = engine.sentenceRequest();
    require(beforeSchema.has_value(), "engine ticket before schema switch");
    Config config;
    engine.switchSchema(secondLexicon, config);
    require(!engine.applySentenceResult(*beforeSchema, resultFor(u"旧方案")),
        "schema switch rejects old ticket");
    const auto afterSchema = engine.sentenceRequest();
    require(afterSchema.has_value() && afterSchema->raw == u"a", "schema switch preserves valid raw");
    require(engine.applySentenceResult(*afterSchema, resultFor(u"新方案")),
        "schema switch accepts fresh ticket");

    const auto beforeResource = engine.sentenceRequest();
    require(beforeResource.has_value(), "engine ticket before resource change");
    engine.enableSentenceInput(true, 22);
    require(!engine.applySentenceResult(*beforeResource, resultFor(u"旧资源")),
        "resource revision rejects old ticket");
    const auto afterResource = engine.sentenceRequest();
    require(afterResource.has_value(), "resource revision creates fresh ticket");
    require(engine.applySentenceResult(*afterResource, resultFor(u"新资源")),
        "resource revision accepts fresh ticket");
}

void testDirectoryImport(const std::filesystem::path& directory) {
    const auto schema = directory / "schema";
    std::filesystem::create_directories(schema);
    {
        std::ofstream output(schema / "虎整句.txt", std::ios::binary);
        output << "我们\two\t100\n你好\tnh\t50\n";
    }
    auto imported = importLexiconDirectory(schema, {}, "zh-CN");
    require(imported.main.size() == 2, "directory import main entries");
    auto bytes = serializeImportedLexicon(imported);
    require(bytes.size() > 128, "serialized lexicon header");
}

tigerime::KeyOutcome sendBridgeKey(
    std::intptr_t handle,
    int vk,
    bool shift = false,
    bool ctrl = false,
    bool alt = false) {
    tigerime::KeyInput down;
    down.vk = vk;
    down.down = true;
    down.shift = shift;
    down.ctrl = ctrl;
    down.alt = alt;
    auto result = tigerime::processKey(handle, down);
    for (int attempt = 0; attempt < 3 && result.awaitSentenceDecode; ++attempt) {
        require(tigerime::decodeSentence(handle), "bridge sentence decode");
        result = tigerime::processKey(handle, down);
    }
    require(!result.awaitSentenceDecode, "bridge sentence decode did not settle");
    if (tigerime::snapshot(handle).sentenceDecodePending) {
        tigerime::decodeSentence(handle);
    }
    tigerime::KeyInput up = down;
    up.down = false;
    auto released = tigerime::processKey(handle, up);
    result.commit += released.commit;
    result.handled = result.handled || released.handled;
    if (tigerime::snapshot(handle).sentenceDecodePending) {
        tigerime::decodeSentence(handle);
    }
    return result;
}

void sendBridgeKeyWithoutDecode(std::intptr_t handle, int vk) {
    tigerime::KeyInput down;
    down.vk = vk;
    down.down = true;
    tigerime::processKey(handle, down);
    down.down = false;
    tigerime::processKey(handle, down);
}

void requireSameCandidates(
    const std::vector<tigerime::CandidateData>& left,
    const std::vector<tigerime::CandidateData>& right,
    const char* reason) {
    require(left.size() == right.size(), reason);
    for (std::size_t index = 0; index < left.size(); ++index) {
        require(left[index].display == right[index].display &&
            left[index].commit == right[index].commit &&
            left[index].annotation == right[index].annotation, reason);
    }
}

void testBridgeUserStorePersistence(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-user";
    std::filesystem::create_directories(root);
    const auto dictionaryPath = writeFixture(
        root,
        buildImportedLexicon(parseLexiconRows(
            u"我\two\t100\n握\two\t90\n", false)),
        u"tiger.tcd");
    const auto userPath = root / "user.tsv";
    const auto learningPath = root / "learning.tsv";

    auto handle = tigerime::createSession(
        dictionaryPath.string(), {}, {}, userPath.string(), learningPath.string());
    const auto initial = tigerime::status(handle);
    require(initial.dictionaryLoaded, "bridge dictionary loaded");
    require(!initial.sentenceLoaded, "bridge sentence absent");

    sendBridgeKey(handle, 'W');
    sendBridgeKey(handle, 'O');
    auto typed = tigerime::snapshot(handle);
    require(typed.raw == u"wo", "bridge raw composition");
    require(typed.candidates.size() == 2, "bridge candidates present");
    require(typed.candidates[0].commit == u"我", "bridge first candidate");

    sendBridgeKey(handle, '2', false, true);
    auto reordered = tigerime::snapshot(handle);
    require(reordered.candidates[0].commit == u"握", "bridge ctrl-number reorder");
    tigerime::destroySession(handle);

    auto reopened = tigerime::createSession(
        dictionaryPath.string(), {}, {}, userPath.string(), learningPath.string());
    sendBridgeKey(reopened, 'W');
    sendBridgeKey(reopened, 'O');
    auto persisted = tigerime::snapshot(reopened);
    require(persisted.candidates.size() == 2, "persisted candidates present");
    require(persisted.candidates[0].commit == u"握", "user store persisted ordering");
    require(tigerime::configureShortcut(
        reopened, 4, 1, true, false, true, true, true, false, true, true, false),
        "bridge configure shortcut");
    auto compact = tigerime::snapshot(reopened);
    require(compact.candidates.size() == 1, "external keyboard page size applied");
    require(compact.allCandidates.size() == 2, "soft keyboard candidates ignore page size");
    sendBridgeKey(reopened, 187);
    const auto secondPage = tigerime::snapshot(reopened);
    require(secondPage.page == 1, "external keyboard page advanced");
    require(secondPage.candidates.size() == 1 && secondPage.candidates[0].commit == u"我",
        "external keyboard shows paged candidate");
    require(secondPage.allCandidates.size() == 2 && secondPage.allCandidates[0].commit == u"握",
        "complete candidate order remains absolute");
    const auto absolute = tigerime::selectCandidate(reopened, 0);
    require(absolute.handled && absolute.commit == u"握",
        "soft keyboard absolute candidate selection ignores current page");
    sendBridgeKey(reopened, 'W');
    sendBridgeKey(reopened, 'O');
    sendBridgeKey(reopened, 187);
    const auto pageOnly = tigerime::snapshot(reopened, true);
    require(pageOnly.page == 1 && pageOnly.total == 2 && pageOnly.candidates.size() == 1 &&
        !pageOnly.candidates[0].commit.empty() && pageOnly.allCandidates.empty(),
        "page-only snapshot transfers only the current page");
    const auto pageOnlyCommit = pageOnly.candidates[0].commit;
    const auto pageOnlySelected = tigerime::selectCandidateChecked(
        reopened, 1, pageOnly.version, pageOnlyCommit);
    require(pageOnlySelected.handled && pageOnlySelected.commit == pageOnlyCommit,
        "page-only snapshot version selects the displayed page candidate");
    sendBridgeKey(reopened, 'W');
    sendBridgeKey(reopened, 'O');
    const auto fullPage = tigerime::snapshot(reopened);
    require(fullPage.allCandidates.size() == 2 && fullPage.candidates.size() == 1,
        "full snapshot keeps complete soft keyboard candidates");
    const auto absoluteCommit = fullPage.allCandidates[1].commit;
    const auto absoluteSelected = tigerime::selectCandidateChecked(
        reopened, 1, fullPage.version, absoluteCommit);
    require(absoluteSelected.handled && absoluteSelected.commit == absoluteCommit,
        "full snapshot version keeps absolute candidate selection");
    tigerime::destroySession(reopened);
}

void testBridgeTraditionalInput(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-traditional";
    std::filesystem::create_directories(root);
    const auto dictionaryPath = writeFixture(
        root,
        buildImportedLexicon(parseLexiconRows(
            u"鼠标\tsb\t100\n头发\tfa\t100\n发展\tfa\t90\n皇后\tfa\t80\n",
            false)),
        u"traditional.tcd");

    auto handle = tigerime::createSession(
        dictionaryPath.string(), {}, {}, {}, {});
    sendBridgeKey(handle, 'S');
    sendBridgeKey(handle, 'B');
    const auto simplified = tigerime::snapshot(handle);
    require(simplified.candidates.size() == 1 &&
        simplified.candidates[0].display == u"鼠标" &&
        simplified.candidates[0].commit == u"鼠标", "traditional off keeps simplified");

    require(tigerime::setTraditionalMode(handle, 1), "set general traditional mode");
    const auto general = tigerime::snapshot(handle);
    require(general.raw == u"sb", "traditional mode keeps raw code");
    require(general.candidates.size() == 1 &&
        general.candidates[0].display == u"鼠標" &&
        general.candidates[0].commit == u"鼠標", "general snapshot conversion");

    require(tigerime::setTraditionalMode(handle, 2), "set taiwan traditional mode");
    const auto taiwan = tigerime::snapshot(handle);
    require(taiwan.candidates.size() == 1 &&
        taiwan.candidates[0].commit == u"滑鼠", "taiwan snapshot conversion");

    const auto selected = tigerime::selectCandidateChecked(
        handle, 0, taiwan.version, u"滑鼠");
    require(selected.handled && selected.commit == u"滑鼠",
        "checked selection accepts converted commit");
    const auto afterSelect = tigerime::snapshot(handle);
    require(afterSelect.raw.empty(), "traditional selection commits composition");

    sendBridgeKey(handle, 'F');
    sendBridgeKey(handle, 'A');
    require(tigerime::setTraditionalMode(handle, 1), "switch back to general");
    const auto phrases = tigerime::snapshot(handle);
    require(phrases.candidates.size() == 3 &&
        phrases.candidates[0].commit == u"頭髮" &&
        phrases.candidates[1].commit == u"發展" &&
        phrases.candidates[2].commit == u"皇后",
        "general phrase ambiguity conversion");
    require(tigerime::convertTraditionalText(u"软件", 2) == u"軟體",
        "standalone text conversion");

    require(tigerime::setTraditionalMode(handle, 0), "disable traditional mode");
    const auto offAgain = tigerime::snapshot(handle);
    require(offAgain.candidates.size() == 3 &&
        offAgain.candidates[0].commit == u"头发",
        "disabling traditional restores simplified snapshot");
    tigerime::destroySession(handle);
}

void testBridgeGroupedInput(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-grouped";
    std::filesystem::create_directories(root);
    const auto dictionaryPath = writeFixture(
        root,
        buildImportedLexicon(parseLexiconRows(
            u"甲\tqe\t100\n乙\tqr\t90\n丙\twe\t80\n", false)),
        u"tiger.tcd");
    auto handle = tigerime::createSession(
        dictionaryPath.string(), {}, {}, (root / "user.tsv").string(),
        (root / "learning.tsv").string());
    tigerime::processLetterGroup(handle, u"qw");
    tigerime::processLetterGroup(handle, u"er");
    auto grouped = tigerime::snapshot(handle);
    require(grouped.raw.size() == 2, "bridge grouped raw occupies logical positions");
    require(grouped.compositionGroups.size() == 2 &&
        grouped.compositionGroups[0] == u"qw" && grouped.compositionGroups[1] == u"er",
        "bridge grouped composition metadata");
    require(grouped.surface == u"[qw][er]", "bridge grouped surface");
    require(grouped.candidates.size() == 3, "bridge grouped candidates");
    require(tigerime::setCompositionGroups(handle, {u"qw", u"er"}), "bridge set grouped composition");
    const auto selected = tigerime::selectCandidate(handle, 0);
    require(selected.handled && selected.commit == u"甲", "bridge grouped candidate selection");
    tigerime::destroySession(handle);
}

void testBridgeSentenceLearningAndPrivacy(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-sentence";
    std::filesystem::create_directories(root);
    const auto dictionaryPath = writeFixture(
        root,
        buildImportedLexicon(parseLexiconRows(
            u"我\two\t100\n", false)),
        u"tiger.tcd");
    const auto sentencePath = writeFixture(
        root,
        prepareSentenceLexicon({
            {u"ab", {u"甲", u"乙"}},
            {u"cd", {u"丙"}},
            {u"abcd", {u"己"}}
        }),
        u"sentence.tcd");

    const auto learningPath = root / "learning.tsv";
    auto handle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, learningPath.string());
    const auto loaded = tigerime::status(handle);
    require(loaded.sentenceLoaded, "bridge sentence dictionary loaded");
    require(loaded.learningCount == 0, "bridge learning starts empty");

    sendBridgeKey(handle, 'A');
    sendBridgeKey(handle, 'B');
    sendBridgeKey(handle, 'C');
    sendBridgeKey(handle, 'D');
    auto decoded = tigerime::snapshot(handle);
    require(decoded.raw == u"abcd", "bridge sentence raw");
    require(decoded.candidates.size() >= 2, "bridge sentence candidates");

    const auto selected = tigerime::selectCandidate(handle, 1);
    require(selected.handled, "bridge sentence selection");
    require(!selected.commit.empty(), "bridge sentence commit");
    require(tigerime::learningCount(handle) > 0, "bridge sentence learning persisted");
    require(tigerime::clearLearning(handle), "bridge clear learning");
    require(tigerime::learningCount(handle) == 0, "bridge learning cleared");
    require(tigerime::setCompositionRaw(handle, u"ab"), "bridge set composition raw");
    require(tigerime::snapshot(handle).raw == u"ab", "bridge composition raw updated");
    require(tigerime::setCompositionRaw(handle, u""), "bridge clear composition raw");
    require(tigerime::snapshot(handle).raw.empty(), "bridge composition raw cleared");

    const auto privateLearningPath = root / "private-learning.tsv";
    auto privateHandle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {},
        (root / "private-user.tsv").string(), privateLearningPath.string());
    tigerime::setPrivateInput(privateHandle, true);
    sendBridgeKey(privateHandle, 'A');
    sendBridgeKey(privateHandle, 'B');
    sendBridgeKey(privateHandle, 'C');
    sendBridgeKey(privateHandle, 'D');
    require(tigerime::snapshot(privateHandle).candidates.size() >= 2,
        "private sentence candidates");
    tigerime::selectCandidate(privateHandle, 1);
    require(tigerime::learningCount(privateHandle) == 0, "private input does not learn");
    tigerime::destroySession(privateHandle);

    std::u16string error;
    require(!tigerime::loadModel(handle, (root / "missing.bin").string(), error),
        "missing model rejected");
    require(!error.empty(), "missing model error text");
    require(!tigerime::status(handle).modelLoaded, "model remains unloaded");
    tigerime::destroySession(handle);
    tigerime::destroySession(handle);
    bool destroyedSessionRejected = false;
    try {
        (void)tigerime::snapshot(handle);
    } catch (const std::runtime_error&) {
        destroyedSessionRejected = true;
    }
    require(destroyedSessionRejected, "destroyed session rejects late access");
}

void testBridgeSentenceCharsetToggle(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-sentence-charset";
    std::filesystem::create_directories(root);
    const auto dictionaryPath = writeFixture(
        root,
        buildImportedLexicon(parseLexiconRows(u"我\two\t100\n", false)),
        u"tiger.tcd");
    const auto sentencePath = writeFixture(
        root,
        prepareSentenceLexicon({
            {u"ab", {u"丁", u"龘"}},
            {u"cd", {u"龘丁"}}
        }),
        u"sentence.tcd");
    auto handle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, {});
    require(tigerime::configureShortcut(
        handle, 4, 5, true, false, true, true, true, false, false, false, false),
        "sentence charset full configuration");
    sendBridgeKey(handle, 'A');
    sendBridgeKey(handle, 'B');
    auto full = tigerime::snapshot(handle);
    require(full.raw == u"ab" && full.candidates.size() == 2,
        "bridge sentence full charset includes rare single");

    require(tigerime::configureShortcut(
        handle, 4, 5, true, false, true, true, true, false, false, false, true),
        "sentence charset common configuration");
    auto pending = tigerime::snapshot(handle);
    require(pending.raw == u"ab", "sentence charset toggle preserves raw input");
    require(pending.sentenceDecodePending, "sentence charset toggle requests re-decode");
    require(tigerime::decodeSentence(handle), "sentence charset toggle decodes");
    auto common = tigerime::snapshot(handle);
    require(common.raw == u"ab" && common.candidates.size() == 1 &&
        common.candidates[0].commit == u"丁",
        "bridge sentence common charset filters rare single");

    require(tigerime::setCompositionRaw(handle, u"cd"), "bridge sentence phrase raw");
    require(tigerime::decodeSentence(handle), "bridge sentence phrase decode");
    auto phrase = tigerime::snapshot(handle);
    require(phrase.candidates.size() == 1 && phrase.candidates[0].commit == u"龘丁",
        "bridge sentence common charset keeps rare-containing phrase");

    require(tigerime::configureShortcut(
        handle, 4, 5, true, false, true, true, true, false, false, false, false),
        "sentence charset full reconfiguration");
    require(tigerime::decodeSentence(handle), "sentence charset restore decode");
    require(tigerime::setCompositionRaw(handle, u"ab"), "bridge sentence restored raw");
    require(tigerime::decodeSentence(handle), "bridge sentence restored decode");
    require(tigerime::snapshot(handle).candidates.size() == 2,
        "bridge sentence restored full charset");
    tigerime::destroySession(handle);
}

void testBridgeBackgroundDecode(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-background";
    std::filesystem::create_directories(root);
    const auto dictionaryPath = writeFixture(
        root,
        buildImportedLexicon(parseLexiconRows(u"我\two\t100\n", false)),
        u"tiger.tcd");
    const auto sentencePath = writeFixture(
        root,
        prepareSentenceLexicon({
            {u"ab", {u"甲", u"乙"}},
            {u"abc", {u"丙", u"丁"}},
            {u"abcd", {u"戊", u"己"}},
            {u"cd", {u"庚"}}
        }),
        u"sentence.tcd");
    const auto configure = [&](std::intptr_t handle) {
        require(tigerime::configureShortcut(
            handle, 4, 5, true, false, true, true, true, false, false, false, false),
            "background decode configuration");
    };

    auto syncHandle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, {});
    configure(syncHandle);
    for (const int key : {'A', 'B', 'C', 'D'}) {
        sendBridgeKey(syncHandle, key);
    }
    const auto expected = tigerime::snapshot(syncHandle);
    require(expected.raw == u"abcd" && !expected.candidates.empty(),
        "sync sentence snapshot prepared");
    tigerime::destroySession(syncHandle);

    auto asyncHandle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, {});
    configure(asyncHandle);
    tigerime::setDecodeDelayForTests(asyncHandle, 40);
    std::mutex callbackMutex;
    std::condition_variable callbackCv;
    std::uint64_t callbackSequence = 0;
    bool callbackApplied = false;
    tigerime::setSentenceDecodeCallback(
        asyncHandle,
        [&](std::uint64_t sequence, bool applied) {
            {
                std::lock_guard<std::mutex> lock(callbackMutex);
                callbackSequence = sequence;
                callbackApplied = applied;
            }
            callbackCv.notify_all();
        });
    std::uint64_t latestSequence = 0;
    for (const int key : {'A', 'B', 'C', 'D'}) {
        sendBridgeKeyWithoutDecode(asyncHandle, key);
        latestSequence = tigerime::requestSentenceDecode(asyncHandle);
    }
    require(tigerime::waitSentenceDecode(asyncHandle, 5000),
        "background decode settles after A-B-C-D");
    {
        std::unique_lock<std::mutex> lock(callbackMutex);
        require(callbackCv.wait_for(lock, std::chrono::milliseconds(500), [&] {
            return callbackSequence != 0;
        }), "background completion callback arrives");
        require(callbackSequence == latestSequence && callbackApplied,
            "completion callback reports latest applied decode");
    }
    require(tigerime::sentenceDecodeIdle(asyncHandle),
        "background decode queue is empty");
    const auto actual = tigerime::snapshot(asyncHandle);
    require(actual.raw == expected.raw, "background final raw matches sync");
    require(actual.total == expected.total, "background final total matches sync");
    requireSameCandidates(
        actual.allCandidates, expected.allCandidates,
        "background final candidates match sync");
    require(!actual.sentenceDecodePending, "background latest result is current");

    // Rapid requests must keep only the latest state. The controlled delay
    // forces the first task to be cancelled while the queue replaces later ones.
    tigerime::cancel(asyncHandle);
    const std::u16string rapid = u"abcdabcdabcdabcdabcdabcdabcdabcdabcdabcd"
        u"abcdabcdabcdabcdabcdabcdabcdabcdabcdabcd"
        u"abcdabcdabcdabcdabcdabcdabcdabcdabcdabcd";
    for (const auto code : rapid) {
        sendBridgeKeyWithoutDecode(asyncHandle, code - u'a' + 'A');
        tigerime::requestSentenceDecode(asyncHandle);
    }
    require(tigerime::waitSentenceDecode(asyncHandle, 10000),
        "rapid background decode settles");
    const auto rapidSnapshot = tigerime::snapshot(asyncHandle);
    require(rapidSnapshot.raw.size() == rapid.size(),
        "rapid requests preserve the final raw");
    require(tigerime::sentenceDecodeIdle(asyncHandle),
        "rapid background queue remains bounded and idle");

    // Focus change cancels the old-focus task and leaves a pending request
    // that can be decoded with a fresh session identity.
    tigerime::cancel(asyncHandle);
    sendBridgeKeyWithoutDecode(asyncHandle, 'A');
    require(tigerime::requestSentenceDecode(asyncHandle), "focus decode is queued");
    tigerime::focusChanged(asyncHandle);
    require(tigerime::waitSentenceDecode(asyncHandle, 2000),
        "focus change ends the old decode wait");
    require(tigerime::snapshot(asyncHandle).raw == u"a",
        "focus change preserves raw composition");
    require(tigerime::snapshot(asyncHandle).sentenceDecodePending,
        "focus change requires a fresh decode");

    tigerime::unloadModel(asyncHandle);
    require(tigerime::waitSentenceDecode(asyncHandle, 2000),
        "model revision ends background decode wait");
    tigerime::cancel(asyncHandle);

    auto slowHandle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, {});
    configure(slowHandle);
    tigerime::setDecodeDelayForTests(slowHandle, 300);
    const auto slowStart = std::chrono::steady_clock::now();
    for (const int key : {'A', 'B', 'C', 'D'}) {
        sendBridgeKeyWithoutDecode(slowHandle, key);
        tigerime::requestSentenceDecode(slowHandle);
    }
    const auto slowKeysMicros = std::chrono::duration_cast<std::chrono::microseconds>(
        std::chrono::steady_clock::now() - slowStart).count();
    require(slowKeysMicros < 200000,
        "300 ms delayed decode does not block continuous key input");
    require(tigerime::waitSentenceDecode(slowHandle, 5000),
        "slow background decode settles");
    const auto slowSnapshot = tigerime::snapshot(slowHandle);
    require(slowSnapshot.raw == expected.raw &&
        slowSnapshot.total == expected.total,
        "slow background final result matches sync");
    requireSameCandidates(
        slowSnapshot.allCandidates, expected.allCandidates,
        "slow background final candidates match sync");
    tigerime::destroySession(slowHandle);

    auto checkedHandle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, {});
    configure(checkedHandle);
    tigerime::setDecodeDelayForTests(checkedHandle, 40);
    for (const int key : {'A', 'B', 'C', 'D'}) {
        sendBridgeKeyWithoutDecode(checkedHandle, key);
        tigerime::requestSentenceDecode(checkedHandle);
    }
    require(tigerime::waitSentenceDecode(checkedHandle, 5000),
        "checked selection decode settles");
    const auto displayed = tigerime::snapshot(checkedHandle);
    require(displayed.version != 0 && !displayed.allCandidates.empty(),
        "checked selection snapshot exposes a version");
    require(!tigerime::sentenceDecodePending(checkedHandle),
        "lightweight pending query reports a settled decode");
    require(tigerime::snapshot(checkedHandle).version == displayed.version,
        "unchanged snapshot keeps a stable version");
    const auto displayedCommit = displayed.allCandidates.front().commit;
    const auto wrongVersion = tigerime::selectCandidateChecked(
        checkedHandle, 0, displayed.version + 1, displayedCommit);
    require(!wrongVersion.handled && wrongVersion.commit.empty(),
        "stale candidate version is rejected");
    const auto wrongIdentity = tigerime::selectCandidateChecked(
        checkedHandle, 0, displayed.version, displayedCommit + u"x");
    require(!wrongIdentity.handled && wrongIdentity.commit.empty(),
        "stale candidate identity is rejected");
    sendBridgeKeyWithoutDecode(checkedHandle, 'A');
    const auto edited = tigerime::snapshot(checkedHandle);
    require(edited.version != displayed.version,
        "candidate version changes after an edit");
    require(tigerime::sentenceDecodePending(checkedHandle),
        "lightweight pending query reports a stale result");
    tigerime::cancel(checkedHandle);
    for (const int key : {'A', 'B', 'C', 'D'}) {
        sendBridgeKeyWithoutDecode(checkedHandle, key);
        tigerime::requestSentenceDecode(checkedHandle);
    }
    require(tigerime::waitSentenceDecode(checkedHandle, 5000),
        "checked selection decode settles after cancel");
    const auto selectionView = tigerime::snapshot(checkedHandle);
    const auto selected = tigerime::selectCandidateChecked(
        checkedHandle, 0, selectionView.version, selectionView.allCandidates.front().commit);
    require(selected.handled && selected.commit == selectionView.allCandidates.front().commit,
        "current candidate version selects the displayed text");
    tigerime::destroySession(checkedHandle);

    // Destroying a session with an active worker must cancel and join it
    // without a use-after-free or a late result write.
    auto destroyHandle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, {});
    configure(destroyHandle);
    tigerime::setDecodeDelayForTests(destroyHandle, 200);
    sendBridgeKeyWithoutDecode(destroyHandle, 'A');
    require(tigerime::requestSentenceDecode(destroyHandle), "destroy decode is queued");
    tigerime::destroySession(destroyHandle);
}

void testBridgePerformanceMetrics(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-performance";
    std::filesystem::create_directories(root);
    const auto dictionaryPath = writeFixture(
        root,
        buildImportedLexicon(parseLexiconRows(u"我\two\t100\n", false)),
        u"tiger.tcd");
    const auto sentencePath = writeFixture(
        root,
        prepareSentenceLexicon({
            {u"ab", {u"甲", u"乙"}},
            {u"cd", {u"丙"}}
        }),
        u"sentence.tcd");
    auto handle = tigerime::createSession(
        dictionaryPath.string(), sentencePath.string(), {}, {}, {});

    tigerime::setPerformanceDiagnostics(handle, false);
    tigerime::beginPerformanceRequest(handle, 1);
    sendBridgeKey(handle, 'A');
    const auto disabled = tigerime::performanceMetrics(handle, 1);
    require(disabled.requestId == 0 && disabled.decodeCount == 0,
        "disabled performance diagnostics stay silent");

    tigerime::setPerformanceDiagnostics(handle, true);
    tigerime::beginPerformanceRequest(handle, 2);
    sendBridgeKey(handle, 'A');
    const auto first = tigerime::performanceMetrics(handle, 2);
    require(first.requestId == 2, "performance request id");
    require(first.decodeCount >= 1, "performance decode count");
    require(first.snapshotCount >= 1, "performance snapshot count");
    tigerime::beginPerformanceRequest(handle, 3);
    sendBridgeKey(handle, 'B');
    const auto second = tigerime::performanceMetrics(handle, 3);
    require(second.requestId == 3 && second.decodeCount >= 1,
        "performance request resets without mixing request ids");
    require(tigerime::performanceMetrics(handle, 2).requestId == 0,
        "stale performance request is not readable");
    tigerime::destroySession(handle);
}

void testBridgeRawCopy(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-copy";
    std::filesystem::create_directories(root);
    const auto source = root / "source.bin";
    {
        std::ofstream output(source, std::ios::binary);
        output << "abcdef";
    }
    const int fd = ::open(source.c_str(), O_RDONLY);
    require(fd >= 0, "raw copy source open");
    const auto destination = root / "destination.bin";
    require(tigerime::copyRawFile(fd, 1, 3, destination.string()), "raw copy succeeds");
    ::close(fd);
    std::ifstream input(destination, std::ios::binary);
    std::string content((std::istreambuf_iterator<char>(input)), std::istreambuf_iterator<char>());
    require(content == "bcd", "raw copy range");
}

std::vector<std::uint8_t> gzipBytes(const std::string& data) {
    z_stream stream{};
    require(deflateInit2(&stream, Z_BEST_COMPRESSION, Z_DEFLATED, 15 + 16, 8, Z_DEFAULT_STRATEGY) == Z_OK,
        "gzip init");
    std::vector<std::uint8_t> output(deflateBound(&stream, data.size()));
    stream.next_in = reinterpret_cast<Bytef*>(const_cast<char*>(data.data()));
    stream.avail_in = static_cast<uInt>(data.size());
    stream.next_out = output.data();
    stream.avail_out = static_cast<uInt>(output.size());
    const int status = deflate(&stream, Z_FINISH);
    const auto written = static_cast<std::size_t>(stream.total_out);
    deflateEnd(&stream);
    require(status == Z_STREAM_END, "gzip deflate");
    output.resize(written);
    return output;
}

void testBridgeRawInflate(const std::filesystem::path& directory) {
    const auto root = directory / "bridge-inflate";
    std::filesystem::create_directories(root);
    std::string expected;
    for (int i = 0; i < 4096; i++) {
        expected += "虎码输入法 gzip raw file ";
    }
    const auto compressed = gzipBytes(expected);
    const auto prefix = std::uint64_t{7};
    const auto source = root / "source.bin";
    {
        std::ofstream output(source, std::ios::binary);
        output << "prefix!";
        output.write(reinterpret_cast<const char*>(compressed.data()),
            static_cast<std::streamsize>(compressed.size()));
    }
    const int fd = ::open(source.c_str(), O_RDONLY);
    require(fd >= 0, "gzip source open");
    require(tigerime::gzipRawFileSize(fd, prefix, compressed.size()) ==
        static_cast<std::int64_t>(expected.size()), "gzip raw size");
    const auto compressedHash = tigerime::rawFileSha256(fd, prefix, compressed.size());
    require(compressedHash.size() == 64, "raw sha256 hex length");
    require(tigerime::rawFileSha256(fd, 0, compressed.size() + prefix) !=
        compressedHash, "raw sha256 covers exact range");
    require(tigerime::rawFileSha256(fd, compressed.size() + prefix, 16).empty(),
        "raw sha256 rejects out-of-range read");
    {
        const auto abcFile = root / "abc.bin";
        { std::ofstream output(abcFile, std::ios::binary); output << "abc"; }
        const int abcFd = ::open(abcFile.c_str(), O_RDONLY);
        require(abcFd >= 0, "abc open");
        require(tigerime::rawFileSha256(abcFd, 0, 3) ==
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "sha256 abc vector");
        ::close(abcFd);
    }
    const auto destination = root / "destination.tcd";
    require(tigerime::inflateRawFile(fd, prefix, compressed.size(), destination.string()) ==
        static_cast<std::int64_t>(expected.size()), "inflate raw file");
    std::ifstream input(destination, std::ios::binary);
    std::string content((std::istreambuf_iterator<char>(input)), std::istreambuf_iterator<char>());
    require(content == expected, "inflate content");
    require(tigerime::gzipRawFileSize(fd, prefix, 4) < 0, "short gzip rejected");
    require(tigerime::gzipRawFileSize(fd, prefix, compressed.size() - 4) !=
        static_cast<std::int64_t>(expected.size()), "truncated gzip size mismatch");
    const auto failed = root / "failed.tcd";
    require(tigerime::inflateRawFile(fd, prefix, compressed.size() - 4, failed.string()) < 0,
        "truncated inflate rejected");
    require(!std::filesystem::exists(failed), "failed inflate leaves no file");
    ::close(fd);
}
}

int main() {
    try {
        const auto temp = std::filesystem::temp_directory_path() / "tiger-ime-host-tests";
        std::filesystem::remove_all(temp);
        std::filesystem::create_directories(temp);
        testImporterMergesRows();
    testAnnotationKeepsMultiPronunciations();
    testFullCodeSkipsSymbolPrefixes();
        testUppercaseAndTimerParsing();
        testDictionaryRoundTripAndTyping(temp);
        testCommonCharsetFilter(temp);
        testSentenceLexiconCharsetFilter(temp);
        testCompositionEditingAndSelectionSymbols(temp);
        testGroupedOrdinaryInput(temp);
        testTemporaryPinyinGroupedInput(temp);
        testNineKeyCandidateSnapshot(temp);
        testLayoutPerformanceReplay(temp);
        testGroupedSentenceInput(temp);
        testGroupedSentenceSearch(temp);
        testSentenceIncrementalDecode(temp);
        testFivegramScoreCache(temp);
        testSentenceLongMemoryControl(temp);
        testSentenceSearchWidthComparison(temp);
        testGroupedLearningDiffUsesExpandedCode();
        testSentenceSessionAndStaleGeneration(temp);
        testSentenceTicketLifecycle(temp);
        testDirectoryImport(temp);
        testBridgeUserStorePersistence(temp);
        testBridgeTraditionalInput(temp);
        testBridgeGroupedInput(temp);
        testBridgeSentenceLearningAndPrivacy(temp);
        testBridgeSentenceCharsetToggle(temp);
        testBridgeBackgroundDecode(temp);
        testBridgePerformanceMetrics(temp);
        testBridgeRawCopy(temp);
        testBridgeRawInflate(temp);
        std::cout << "All host core tests passed\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "Host test failure: " << error.what() << '\n';
        return 1;
    }
}
