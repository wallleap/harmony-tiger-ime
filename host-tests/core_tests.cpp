#include "Dictionary.h"
#include "Engine.h"
#include "LexiconDirectory.h"
#include "LexiconImport.h"
#include "LexiconSerialize.h"
#include "SentenceDecoder.h"
#include "SentenceLexicon.h"
#include "SentenceSession.h"
#include "Text.h"
#include "UppercaseText.h"
#include "ime_bridge.h"

#include <cmath>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <limits>
#include <stdexcept>
#include <string>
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
        reopened, 4, 1, true, false, true, true, true, false, true, true),
        "bridge configure shortcut");
    auto compact = tigerime::snapshot(reopened);
    require(compact.candidates.size() <= 1, "page size applied");
    tigerime::destroySession(reopened);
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
        testUppercaseAndTimerParsing();
        testDictionaryRoundTripAndTyping(temp);
        testCompositionEditingAndSelectionSymbols(temp);
        testSentenceSessionAndStaleGeneration(temp);
        testDirectoryImport(temp);
        testBridgeUserStorePersistence(temp);
        testBridgeSentenceLearningAndPrivacy(temp);
        testBridgeRawCopy(temp);
        testBridgeRawInflate(temp);
        std::cout << "All host core tests passed\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "Host test failure: " << error.what() << '\n';
        return 1;
    }
}
