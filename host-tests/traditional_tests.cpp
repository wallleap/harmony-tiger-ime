#include "traditional_chinese.h"

#include <iostream>
#include <stdexcept>
#include <string>

namespace {

void require(bool value, const char* reason) {
    if (!value) {
        throw std::runtime_error(reason);
    }
}

void requireConversion(
    const std::u16string& input,
    int mode,
    const std::u16string& expected,
    const char* reason) {
    const auto actual = tigerime::convertTraditional(input, mode);
    if (actual != expected) {
        throw std::runtime_error(reason);
    }
}

void testModesAndVariants() {
    requireConversion(u"头发发展后来皇后", 0, u"头发发展后来皇后", "mode off");
    requireConversion(
        u"头发发展后来皇后里面软件鼠标内存",
        1,
        u"頭髮發展後來皇后裏面軟件鼠標內存",
        "general conversion");
    requireConversion(
        u"里面软件鼠标内存服务器打印机短信",
        2,
        u"裡面軟體滑鼠記憶體伺服器印表機簡訊",
        "taiwan conversion");
    requireConversion(
        u"里面软件鼠标内存服务器打印机短信",
        3,
        u"裏面軟件鼠標內存服務器打印機短信",
        "hong kong conversion");
}

void testMixedTextAndNormalization() {
    requireConversion(
        u"v2.0 中文输入，OK！头发",
        1,
        u"v2.0 中文輸入，OK！頭髮",
        "mixed text");
    requireConversion(
        u"\uF900\uF901",
        1,
        u"豈更",
        "compatibility ideographs");
    requireConversion(u"", 2, u"", "empty input");
}

void testSegmentationAndRegionalVariants() {
    requireConversion(u"芯片", 1, u"芯片", "segmentation anchor");
    requireConversion(u"芯片", 2, u"晶片", "regional phrase after segmentation");
    requireConversion(u"为卫启台", 1, u"爲衛啓臺", "general character variants");
    requireConversion(u"为卫启台", 2, u"為衛啟臺", "taiwan character variants");
    requireConversion(u"为卫启台", 3, u"為衞啓台", "hong kong character variants");
    requireConversion(u"😀头发", 1, u"😀頭髮", "surrogate pair preservation");
}

void testCacheAndModeSwitch() {
    tigerime::TraditionalConverterCache cache;
    bool hit = true;
    const auto first = cache.convert(u"头发", 1, &hit);
    require(first == u"頭髮" && !hit, "cold cache conversion");
    const auto second = cache.convert(u"头发", 1, &hit);
    require(second == u"頭髮" && hit, "warm cache conversion");
    const auto taiwan = cache.convert(u"里面", 2, &hit);
    require(taiwan == u"裡面" && !hit, "variant switch clears cache");
    cache.clear();
    const auto generalAgain = cache.convert(u"里面", 1, &hit);
    require(generalAgain == u"裏面" && !hit, "cleared cache conversion");
}

}  // namespace

int main() {
    try {
        testModesAndVariants();
        testMixedTextAndNormalization();
        testSegmentationAndRegionalVariants();
        testCacheAndModeSwitch();
        std::cout << "All traditional Chinese tests passed\n";
        return 0;
    } catch (const std::exception& error) {
        std::cerr << "Traditional Chinese test failure: " << error.what() << '\n';
        return 1;
    }
}
