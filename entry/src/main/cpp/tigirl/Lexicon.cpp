#include "Lexicon.h"
#include "CommonCharset.h"
#include "Text.h"
#include <algorithm>
#include <stdexcept>
#include <unordered_set>

namespace tiger {
namespace {
bool starts(std::u16string_view text, std::u16string_view prefix) {
    return text.size() >= prefix.size() && text.substr(0, prefix.size()) == prefix;
}
}
Lexicon::Lexicon(std::shared_ptr<const Dictionary> dictionary) : dictionary_(std::move(dictionary)) {
    if (!dictionary_) throw std::invalid_argument("Lexicon requires a dictionary");
    quick_ = dictionary_->quickSymbols();
}
bool Lexicon::equivalent(const Lexicon& other) const {
    if(dictionary_!=other.dictionary_ || edits_.size()!=other.edits_.size() || addedCodes_!=other.addedCodes_)return false;
    return std::equal(edits_.begin(),edits_.end(),other.edits_.begin(),[](const auto& a,const auto& b) {
        return a.first==b.first && (a.second==b.second || *a.second==*b.second);
    });
}
std::uint32_t Lexicon::lowerBound(Section section, std::u16string_view code) const {
    std::uint32_t low = 0, high = dictionary_->count(section);
    while (low < high) {
        const auto mid = low + (high-low)/2;
        if (dictionary_->at(section, mid).key < code) low = mid+1; else high = mid;
    }
    return low;
}
std::uint32_t Lexicon::lowerBound(std::u16string_view code) const {
    return lowerBound(Section::Main, code);
}
bool Lexicon::hasLonger(Section section, std::u16string_view code, bool includeEmpty) const {
    for (auto i = lowerBound(section, code); i < dictionary_->count(section); ++i) {
        const auto entry = dictionary_->at(section, i);
        if (!starts(entry.key, code)) break;
        if (entry.key.size() <= code.size()) continue;
        if (section == Section::Main) {
            auto edited = edits_.find(entry.key);
            if (edited != edits_.end()) {
                if (includeEmpty || !edited->second->empty()) return true;
            } else if (entry.count || (includeEmpty && (entry.flags & 8))) return true;
        } else if (entry.count) {
            return true;
        }
    }
    if (section != Section::Main) return false;
    for (auto it = edits_.lower_bound(code); it != edits_.end() && starts(it->first,code); ++it)
        if (it->first.size() > code.size() && (includeEmpty || !it->second->empty())) return true;
    return false;
}
Lexicon::Match Lexicon::find(Section section, std::u16string_view key) const {
    Match match;
    match.entry = dictionary_->find(section,key);
    match.count = match.entry.count; match.flags = match.entry.flags;
    if (charsetFiltered_) {
        // User edits fully replace the base candidates for the same code in
        // the Main section; other sections never carry an overlay.
        const auto edited = section == Section::Main ? edits_.find(key) : edits_.end();
        if (edited != edits_.end()) {
            auto indices = std::make_shared<std::vector<std::uint32_t>>();
            const auto size = static_cast<std::uint32_t>(edited->second->size());
            for (std::uint32_t i = 0; i < size; ++i)
                if (!filteredByCommonCharset(commitText((*edited->second)[i]))) indices->push_back(i);
            match.filteredIndices = std::move(indices);
            match.filteredEdited = edited->second;
        } else if (match.count) {
            auto indices = std::make_shared<std::vector<std::uint32_t>>();
            indices->reserve(match.count);
            for (std::uint32_t i = 0; i < match.count; ++i) {
                const auto item = dictionary_->value(match.entry, i);
                if (!filteredByCommonCharset(commitText(item))) indices->push_back(i);
            }
            match.filteredIndices = std::move(indices);
        } else {
            match.filteredIndices = std::make_shared<std::vector<std::uint32_t>>();
        }
        match.count = static_cast<std::uint32_t>(match.filteredIndices->size());
        match.flags = hasLonger(section,key,false) ? 2u : 0u;
        if (match.count == 1 && !(match.flags & 2)) match.flags |= 1;
        if (section == Section::Main && !key.empty() && match.count == 1) {
            const auto head = key.front();
            const bool quick = (head==u';' && (quick_&1)) || (head==u'/' && (quick_&2)) ||
                (head==u'[' && (quick_&4)) || (head==u'z' && (quick_&8));
            if (quick && !hasLonger(Section::Main,key,true)) match.flags |= 4;
        }
        return match;
    }
    if (section != Section::Main) {
        match.flags = hasLonger(section,key,false) ? 2u : 0u;
        if (match.count == 1 && !(match.flags & 2)) match.flags |= 1;
        return match;
    }
    if (edits_.empty()) return match;
    auto edited = edits_.find(key);
    if (edited != edits_.end()) {
        match.edited = edited->second.get();
        match.count = static_cast<std::uint32_t>(match.edited->size());
    }
    match.flags = hasLonger(Section::Main,key,false) ? 2u : 0u;
    if (match.count == 1 && !(match.flags & 2)) match.flags |= 1;
    if (!key.empty() && match.count == 1) {
        const auto head = key.front();
        const bool quick = (head==u';' && (quick_&1)) || (head==u'/' && (quick_&2)) ||
            (head==u'[' && (quick_&4)) || (head==u'z' && (quick_&8));
        if (quick && !hasLonger(Section::Main,key,true)) match.flags |= 4;
    }
    return match;
}
std::u16string_view Lexicon::value(const Match& match, std::uint32_t index) const {
    if (index >= match.count) return {};
    if (match.filteredIndices) {
        const auto source = (*match.filteredIndices)[index];
        if (match.filteredEdited) return std::u16string_view((*match.filteredEdited)[source]);
        return dictionary_->value(match.entry, source);
    }
    return match.edited ? std::u16string_view((*match.edited)[index]) : dictionary_->value(match.entry,index);
}
Lexicon::GroupedMatch Lexicon::findGrouped(std::u16string_view key) const {
    return findGrouped(Section::Main, key);
}
Lexicon::GroupedMatch Lexicon::findGrouped(Section section, std::u16string_view key) const {
    GroupedMatch result;
    if (!groupedCodePresent(key)) {
        const auto exact=find(section,key);
        result.count=exact.count;result.flags=exact.flags;
        result.candidates.reserve(exact.count);
        for(std::uint32_t i=0;i<exact.count;++i) {
            result.candidates.push_back({std::u16string(key),std::u16string(value(exact,i)),i+1});
        }
        return result;
    }
    struct Found {
        std::u16string code;
        std::u16string value;
        std::uint32_t rank=0;
    };
    std::vector<Found> found;
    const auto appendExact=[&](const Match& match,std::u16string_view code) {
        for(std::uint32_t i=0;i<match.count;++i) {
            found.push_back({std::u16string(code),std::u16string(value(match,i)),i+1});
        }
    };
    auto expand=[&](auto&& self,std::size_t position,std::u16string& prefix)->void {
        if(position==key.size()) {
            const auto match=find(section,prefix);
            appendExact(match,prefix);
            result.flags|=match.flags&(2u|4u);
            return;
        }
        const auto token=key[position];
        std::u16string letters;
        if(groupedCodeToken(token))letters=groupedCodeLetters(token);
        else if(token>=u'a'&&token<=u'z')letters=std::u16string(1,token);
        else return;
        for(auto letter:letters) {
            prefix.push_back(letter);
            const auto current=find(section,prefix);
            const bool exact=position+1==key.size();
            bool valid=exact&&(current.count||current.prefix());
            if(!exact)valid=current.count!=0||current.prefix();
            if(valid) {
                if(exact) {
                    appendExact(current,prefix);
                    result.flags|=current.flags&(2u|4u);
                } else {
                    self(self,position+1,prefix);
                }
            }
            prefix.pop_back();
        }
    };
    std::u16string prefix;
    expand(expand,0,prefix);
    std::stable_sort(found.begin(),found.end(),[](const auto& a,const auto& b) {
        if(a.rank!=b.rank)return a.rank<b.rank;
        return a.code<b.code;
    });
    // Traverse in rank/code order so the first occurrence owns the actual
    // code used by selection and user dictionary edits. Never iterate the set.
    std::unordered_set<std::u16string> seen;
    seen.reserve(found.size());
    result.candidates.reserve(found.size());
    for (auto& item : found) {
        if (seen.insert(item.value).second) {
            result.candidates.push_back({std::move(item.code), std::move(item.value), item.rank});
        }
    }
    result.count = static_cast<std::uint32_t>(result.candidates.size());
    if(result.count==1 && !(result.flags&2))result.flags|=1;
    return result;
}
std::uint32_t Lexicon::quickSymbols() const { return quick_; }
std::shared_ptr<const Lexicon> Lexicon::filtered(bool enabled) const {
    auto result = std::make_shared<Lexicon>(*this);
    result->charsetFiltered_ = enabled;
    return result;
}
void Lexicon::rebuildQuickSymbols(std::u16string_view addedKey) {
    auto observe = [&](std::u16string_view key) {
        if (key.empty()) return;
        quick_ |= (key.front()==u';'?1u:0u)|(key.front()==u'/'?2u:0u)|(key.front()==u'['?4u:0u);
        hasA_ |= key.front()==u'a';
        zInside_ |= key.front()!=u'z' && key.find(u'z')!=std::u16string_view::npos;
    };
    if (!quickReady_) {
        for (std::uint32_t i=0; i<dictionary_->count(Section::Main); ++i) {
            auto entry=dictionary_->at(Section::Main,i);
            if (entry.flags&8) observe(entry.key);
        }
        for (const auto& edit:edits_) observe(edit.first);
        quickReady_=true;
    }
    // Original Core retains exact keys even after their last candidate is deleted.
    // Consequently this key inventory only grows; user edits need no table scan.
    observe(addedKey);
    quick_=(quick_&7u)|(!zInside_&&hasA_?8u:0u);
}
std::shared_ptr<const Lexicon> Lexicon::changed(const UserChange& change, bool* didChange) const {
    auto result=std::make_shared<Lexicon>(*this);
    const bool changed=result->applyChange(change);
    if(didChange)*didChange=changed;
    return result;
}
bool Lexicon::applyChange(const UserChange& change) {
    const auto code=normalizeCode(change.code);
    if (code.empty() || change.text.empty()) throw std::invalid_argument("User change requires code and text");
    auto values=std::make_shared<Values>();
    auto current=find(Section::Main,code);
    for (std::uint32_t i=0;i<current.count;++i) values->emplace_back(value(current,i));
    const auto identity=commitText(change.text);
    auto found=std::find_if(values->begin(),values->end(),[&](const auto& text){return commitText(text)==identity;});
    bool changed=false;
    switch(change.kind) {
    case ChangeKind::Add:
        values->erase(std::remove_if(values->begin(),values->end(),[&](const auto& text){return commitText(text)==identity;}),values->end());
        values->push_back(change.text); changed=true; break;
    case ChangeKind::Delete:
        if(found!=values->end()) { values->erase(std::remove_if(values->begin(),values->end(),[&](const auto& text){return commitText(text)==identity;}),values->end()); changed=true; }
        break;
    case ChangeKind::Top:
        if(found!=values->begin() || found==values->end()) {
            std::u16string stored=found==values->end()?std::u16string(identity):*found;
            if(found!=values->end()) values->erase(found);
            values->insert(values->begin(),std::move(stored)); changed=true;
        }
        break;
    case ChangeKind::Advance:
        if(found!=values->end() && found!=values->begin()) { std::iter_swap(found,found-1); changed=true; }
        break;
    }
    if(changed) {
        const auto base=dictionary_->find(Section::Main,code);
        if(!edits_.count(code) && !base.count && !(base.flags&8))addedCodes_.push_back(code);
        edits_[code]=std::move(values); rebuildQuickSymbols(code);
    }
    return changed;
}
}
