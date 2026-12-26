#include "SentenceAutoCommit.h"
#include "Grapheme.h"
#include "GroupedCode.h"
#include <algorithm>
#include <cmath>
#include <map>
#include <set>
namespace tiger {
namespace {
bool starts(std::u16string_view text,std::u16string_view prefix){return text.size()>=prefix.size() && text.substr(0,prefix.size())==prefix;}

}
void SentenceAutoCommit::noteEdit(int unchanged) {
    if(++editCount_>3){reset();return;}
    std::erase_if(trackers_,[&](const Tracker& t){return t.rawLength+options_.minimumRetained>unchanged;});
}
std::optional<SentencePrefixCommit> SentenceAutoCommit::evaluate(const SentenceAutoCommitInput& in,const SentenceDecodeResult& result) {
    decision_="ineligible";
    const auto& raw=result.rawCode;const auto& evidence=result.earlyCommitEvidence;
    if(!in.enabled || in.suspended || !in.matchingLexicon ||
       !(raw==in.raw || (raw.size()+1==in.raw.size() && starts(in.raw,raw))) || raw.size()<=4) {
        decision_=!in.enabled?"off":in.suspended?"suspended":raw.size()<=4?"short":"stale";
        reset();return {};
    }
    const bool currentGeneration=raw==in.raw;
    const bool learnedTruncated=result.learningAffected && evidence.confidenceTruncated;
    // A one-key-old truncated snapshot cannot authorize a commit. Keep
    // the evidence collected when it was current until the next decode.
    if(evidence.confidenceTruncated && !currentGeneration){decision_="stale";return {};}
    // Confidence intentionally excludes final-stage ranking priors. Require
    // every automatic commit to remain a prefix of the candidate displayed
    // first after those priors have reranked the menu. A null top preserves
    // merged incomplete-tail evidence, where no candidate is displayable.
    const auto* visibleTop=result.candidates.empty()?nullptr:&result.candidates.front().text;
    if(!lastSeen_.empty() && lastSeen_==raw){editCount_=0;return mature(in,raw,visibleTop);}
    // A coalesced burst contributes one observation, never one per skipped key.
    // Only reuse matching text + raw boundaries across short append-only gaps.
    constexpr std::size_t maxAppend = 3;
    if(!editCount_ && !lastSeen_.empty() && (raw.size()<=lastSeen_.size() || raw.size()>lastSeen_.size()+maxAppend ||
       !starts(raw,lastSeen_) || !std::all_of(raw.begin()+lastSeen_.size(),raw.end(),inputCodeToken)))
        trackers_.clear();
    const bool editing=editCount_>0;
    editCount_=0;lastSeen_=raw;
    using Key=std::pair<std::u16string_view,int>;
    std::map<Key,const Tracker*> trackerIndex;
    for(const auto& t:trackers_)trackerIndex.emplace(Key{t.text,t.rawLength},&t);
    std::set<Key> visibleBoundaries;
    for(const auto& c:result.candidates)if(!c.text.empty())for(auto b=c.boundary.get();b && b->rawLength>in.committedRaw;b=b->previous.get())
        if(b->textLength>=0 && static_cast<std::size_t>(b->textLength)<=c.text.size())
            visibleBoundaries.emplace(std::u16string_view(c.text).substr(0,b->textLength),b->rawLength);
    std::vector<SentencePrefixEvidence> qualifying;
    std::map<Key,std::size_t> qualifyingIndex;
    for(const auto& p:evidence.prefixes) {
        // Never substitute personalized mass for missing base evidence after pruning.
        if(learnedTruncated && (!std::isfinite(p.baseShare) || p.baseShare<.999 ||
            !std::isfinite(p.share)))continue;
        const double baseShare=std::isnan(p.baseShare)?p.share:p.baseShare;
        if(p.text.empty() || !p.boundaryClosed || p.share<.99 ||
           (evidence.confidenceTruncated && baseShare<.999) || p.rawLength<=in.committedRaw ||
           p.text.size()<=in.committedText.size() || !starts(p.text,in.committedText) ||
           (visibleTop && !starts(*visibleTop,p.text)) || (!evidence.mergedIncompleteTail && !visibleBoundaries.count(Key{p.text,p.rawLength})))continue;
        auto [it,inserted]=qualifyingIndex.emplace(Key{p.text,p.rawLength},qualifying.size());
        if(inserted)qualifying.push_back(p);else qualifying[it->second]=p;
    }
    const bool retain=(evidence.mergedIncompleteTail && !options_.countMergedTail) ||
        (qualifying.empty() && (evidence.neutralLowConfidence || evidence.mergedIncompleteTail));
    std::vector<Tracker> next;
    if(retain && (learnedTruncated || editing)) {
        // A weak or missing observation breaks the run, even on incomplete tails.
        trackers_.clear();decision_=learnedTruncated?"learn_weak":"edit_weak";return {};
    } else if(retain) {
        std::map<Key,const SentencePrefixEvidence*> evidenceIndex;
        if(!trackers_.empty())for(const auto& p:evidence.prefixes)
            evidenceIndex.emplace(Key{p.text,p.rawLength},&p);
        for(auto t:trackers_) {
            auto found=evidenceIndex.find(Key{t.text,t.rawLength});if(found==evidenceIndex.end())continue;
            const auto* self=found->second;
            bool contradicted=false;
            for(const auto& p:evidence.prefixes) {
                if(p.text.empty() || p.text==t.text || starts(p.text,t.text) || starts(t.text,p.text))continue;
                std::size_t stem=0;while(stem<p.text.size() && stem<t.text.size() && p.text[stem]==t.text[stem])++stem;
                if(stem && stem<t.text.size() && p.share>self->share){contradicted=true;break;}
            }
            if(contradicted || ++t.gap>3)continue;
            t.share=self->share;
            if(evidence.neutralLowConfidence){t.evidence=0;t.strong=0;}
            next.push_back(std::move(t));
        }
    } else {
        for(const auto& p:qualifying) {
            auto old=trackerIndex.find(Key{p.text,p.rawLength});
            Tracker t=old==trackerIndex.end()?Tracker{p.text,p.rawLength}:*old->second;
            t.evidence=std::min(std::max(1,options_.requiredEvidence),t.evidence+1);
            const double baseShare=std::isnan(p.baseShare)?p.share:p.baseShare;
            t.strong=baseShare>=.999?std::min(std::max(1,options_.requiredStrong),t.strong+1):0;
            t.gap=0;t.share=p.share;next.push_back(std::move(t));
        }
    }
    trackers_=std::move(next);return mature(in,raw,visibleTop);
}
std::optional<SentencePrefixCommit> SentenceAutoCommit::mature(const SentenceAutoCommitInput& in,std::u16string_view raw,const std::u16string* visibleTop) {
    const Tracker* best=nullptr;std::size_t bestLength=0;
    const int retained=in.configuredRetained>0?std::max(options_.minimumRetained,in.configuredRetained):options_.minimumRetained;
    if(trackers_.empty()){decision_="no_prefix";return {};}
    decision_="evidence";
    const auto committedElements=wordTextElements(in.committedText).size();
    for(const auto& t:trackers_) {
        if((t.evidence<options_.requiredEvidence && t.strong<options_.requiredStrong) ||
           t.rawLength<=in.committedRaw || t.rawLength>static_cast<int>(raw.size()) ||
           t.text.size()<=in.committedText.size() || !starts(t.text,in.committedText) ||
           (visibleTop && !starts(*visibleTop,t.text)))continue;
        const auto totalElements=wordTextElements(t.text).size();
        const int targetElements=totalElements>committedElements?
            static_cast<int>(totalElements-committedElements):0;
        if(targetElements<in.minimumCharacters){decision_="min_chars";continue;}
        int protectedBoundary=t.rawLength;
        if(in.competingBoundaryEnd)protectedBoundary=std::max(
            protectedBoundary,in.competingBoundaryEnd(raw,in.committedRaw,t.rawLength,targetElements));
        if(in.liveCursor>=0 && in.liveCursor<static_cast<int>(in.raw.size())-in.committedRaw &&
           in.committedRaw+in.liveCursor-protectedBoundary<retained){decision_="cursor";continue;}
        if(static_cast<int>(raw.size())-protectedBoundary<retained){decision_="tail";continue;}
        const auto length=totalElements;
        if(!best || length>bestLength || (length==bestLength && (t.share>best->share || (t.share==best->share && t.rawLength<best->rawLength)))) {
            best=&t;bestLength=length;
        }
    }
    if(!best)return {};
    decision_="spacing";
    if(static_cast<int>(raw.size())-in.lastAutoCommitRaw<3 || wordTextElements(std::u16string_view(best->text).substr(in.committedText.size())).empty())return {};
    decision_="commit";
    SentencePrefixCommit commit{best->text,best->rawLength};reset();return commit;
}
}
