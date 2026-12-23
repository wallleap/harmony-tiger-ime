#pragma once

#include <cstddef>
#include <cstdint>
#include <list>
#include <string>
#include <string_view>
#include <unordered_map>

namespace tigerime {

inline constexpr int kTraditionalModeOff = 0;
inline constexpr int kTraditionalModeGeneral = 1;
inline constexpr int kTraditionalModeTaiwan = 2;
inline constexpr int kTraditionalModeHongKong = 3;

int normalizeTraditionalMode(int mode);
std::u16string convertTraditional(std::u16string_view text, int mode);

class TraditionalConverterCache {
public:
    std::u16string convert(std::u16string_view text, int mode, bool* cacheHit = nullptr);
    void clear();

private:
    struct Entry {
        std::u16string key;
        std::u16string value;
    };

    void clearLocked();
    void evictIfNeeded(std::size_t incomingUnits);
    void touch(std::list<Entry>::iterator entry);

    struct KeyHash {
        using is_transparent = void;

        std::size_t operator()(std::u16string_view value) const noexcept {
            std::uint64_t hash = 1469598103934665603ULL;
            for (const char16_t unit : value) {
                hash ^= static_cast<std::uint16_t>(unit);
                hash *= 1099511628211ULL;
            }
            return static_cast<std::size_t>(hash);
        }

        std::size_t operator()(const std::u16string& value) const noexcept {
            return (*this)(std::u16string_view(value));
        }
    };

    struct KeyEqual {
        using is_transparent = void;

        bool operator()(std::u16string_view left, std::u16string_view right) const noexcept {
            return left == right;
        }
    };

    int mode_ = kTraditionalModeOff;
    std::size_t totalKeyUnits_ = 0;
    std::list<Entry> order_;
    std::unordered_map<std::u16string, std::list<Entry>::iterator, KeyHash, KeyEqual> index_;
};

}  // namespace tigerime
