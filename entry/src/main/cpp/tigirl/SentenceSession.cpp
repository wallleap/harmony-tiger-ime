#include "SentenceSession.h"
#include "GroupedCode.h"
#include <algorithm>
#include <atomic>
#include <cmath>
#include "Unicode.h"
#include "Grapheme.h"
namespace tiger {
namespace {
std::atomic<std::uint64_t> nextIdentity{1};
bool starts(std::u16string_view text,std::u16string_view prefix){return text.substr(0,prefix.size())==prefix;}
std::u16string trimAfter(std::u16string_view segmented,int count) {
    std::size_t i=0;for(;i<segmented.size() && count>0;++i)if(segmented[i]!=u' ')--count;
    while(i<segmented.size() && segmented[i]==u' ')++i;
    return std::u16string(segmented.substr(i));
}
}
SentenceSession::SentenceSession():identity_(nextIdentity.fetch_add(1,std::memory_order_relaxed)){}
void SentenceSession::clear() {
    learningBaseline_.reset();pendingLearning_.clear();readyLearning_.clear();
    resetAutomaticState();lastAutoCommitRaw_=0;tabPending_=false;locks_.clear();
    raw_.clear();committed_.clear();committedRaw_=selected_=0;suspended_=continuation_=hasResult_=false;
    result_=std::make_shared<SentenceDecodeResult>();++generation_;
}
void SentenceSession::start(std::u16string raw,std::uint64_t resources,bool continuation) {
    clear();resources_=resources;raw_=std::move(raw);continuation_=continuation;edited();
}
void SentenceSession::invalidatePending(bool discardResult){
    resetAutomaticState();
    if(discardResult){hasResult_=false;result_=std::make_shared<SentenceDecodeResult>();}
    if(active())edited();
}
void SentenceSession::beginInputSession() {
    // Keep the composition and locked boundaries, but make every request from
    // the old focus stale. A fresh identity is required because generation
    // alone can coincidentally repeat after clear/edit sequences.
    identity_=nextIdentity.fetch_add(1,std::memory_order_relaxed);
    resetAutomaticState();
    tabPending_=false;suspended_=continuation_=false;
    learningBaseline_.reset();pendingLearning_.clear();readyLearning_.clear();
    hasResult_=false;result_=std::make_shared<SentenceDecodeResult>();
    selected_=0;++generation_;
}
void SentenceSession::edited(){
    learningBaseline_.reset();selected_=0;++generation_;
    compactCommitted();
}
void SentenceSession::compactCommitted(std::shared_ptr<const SentencePathBoundary> end) {
    // Rebase only after an edit invalidates the menu. Until then selection
    // and learning must still see the exact offsets of the published result.
    constexpr int batchCodes=16;
    constexpr int contextEdges=18; // 16-character learned span + two context characters
    const auto prior=activeLock();
    const int locked=prior?static_cast<int>(prior->rawCode.size()):0;
    if(!end && (!hasResult_ || tabPending_ || !pendingLearning_.empty() || emptyCodePending_ ||
       committedRaw_-locked<batchCodes))return;
    if(!end)for(const auto& c:result_->candidates) {
        if(!starts(c.text,committed_))continue;
        auto b=c.boundary;
        while(b && b->rawLength>committedRaw_)b=b->previous;
        if(b && b->rawLength==committedRaw_ && b->textLength==static_cast<int>(committed_.size())){
            end=b;break;
        }
    }
    // Incomplete tails may lack a visible segmentation. Defer until a
    // matching path is available rather than guessing a code boundary.
    if(!end)return;
    std::vector<const SentencePathBoundary*> keep;
    auto cut=end;
    while(cut && keep.size()<contextEdges){keep.push_back(cut.get());cut=cut->previous;}
    const int dropRaw=cut?cut->rawLength:0,dropText=cut?cut->textLength:0;
    auto seed=std::make_shared<SentenceLockedPrefix>();
    seed->supplement=result_->supplemental;
    seed->learning=result_->learningSnapshot;
    seed->learningMode=result_->learningMode;
    if(auto graph=result_->supplemental;graph && !graph->empty()) {
        if(prior && prior->supplement.lock()==graph)seed->supplementStart=prior->supplementStart;
        for(const auto& element:wordTextElements(std::u16string_view(committed_).substr(0,dropText))) {
            double reward=0;
            seed->supplementStart=graph->advance(seed->supplementStart,element,reward);
        }
    }
    for(auto i=keep.rbegin();i!=keep.rend();++i) {
        auto b=std::make_shared<SentencePathBoundary>(**i);
        b->previous=seed->boundary;b->rawLength-=dropRaw;b->textLength-=dropText;
        b->learningScore-=cut?cut->learningScore:0;
        b->learningRawStart=std::max(0,b->learningRawStart-dropRaw);
        b->learningTextStart=std::max(0,b->learningTextStart-dropText);
        b->textHash=0; // recomputed by the decoder from the retained edges
        seed->boundary=std::move(b);
    }
    raw_.erase(0,dropRaw);committed_.erase(0,dropText);committedRaw_-=dropRaw;
    lastAutoCommitRaw_=std::max(0,lastAutoCommitRaw_-dropRaw);
    seed->rawCode=raw_.substr(0,committedRaw_);seed->text=committed_;
    locks_.assign(1,std::move(seed));
    resetAutomaticState();hasResult_=false;result_=std::make_shared<SentenceDecodeResult>();
}
bool SentenceSession::editLive(std::u16string_view live,int editStart) {
    if(live.empty() || live.size()>128 || editStart<0)return false;
    const auto old=std::u16string_view(raw_).substr(committedRaw_);
    const auto same=std::mismatch(old.begin(),old.end(),live.begin(),live.end()).first-old.begin();
    const int unchanged=committedRaw_+std::min(editStart,static_cast<int>(same));
    if(old.size()+1==live.size() || live.size()+1==old.size())autoCommit_.noteEdit(unchanged);
    else autoCommit_.reset();
    resetEmptyCodePending();tabPending_=false;suspended_=false;
    while(!locks_.empty() && locks_.back()->rawCode.size()>static_cast<std::size_t>(unchanged))locks_.pop_back();
    std::erase_if(pendingLearning_,[&](const auto& event){return event.rawEnd>unchanged;});
    raw_.resize(committedRaw_);raw_.append(live);
    edited();return true;
}
bool SentenceSession::append(char16_t code) {
    if(raw_.size()-committedRaw_>=128)return false;
    raw_+=static_cast<char16_t>(code==0x0130?code:unicode::toLower(code));edited();return true;
}
void SentenceSession::backspace() {
    resetAutomaticState();
    if(raw_.size()<=static_cast<std::size_t>(committedRaw_+1)){clear();return;}
    raw_.pop_back();tabPending_=false;learningBaseline_.reset();
    pendingLearning_.erase(std::remove_if(pendingLearning_.begin(),pendingLearning_.end(),[&](const auto& e){
        return static_cast<int>(raw_.size())<=e.rawEnd;
    }),pendingLearning_.end());
    while(!locks_.empty() && locks_.back()->rawCode.size()>static_cast<std::size_t>(committedRaw_) && raw_.size()<=locks_.back()->rawCode.size())locks_.pop_back();
    edited();
}
void SentenceSession::changeResources(std::uint64_t resources) {
    if(resources_==resources)return;
    resetAutomaticState();
    // Delivered text is immutable even when the new dictionary or selection
    // policy cannot generate it. Never carry unconfirmed locks or old rewards.
    if(committedRaw_>0) {
        auto fixed=std::make_shared<SentenceLockedPrefix>();
        fixed->rawCode=raw_.substr(0,committedRaw_);
        fixed->text=committed_;
        if(auto prior=activeLock()) {
            fixed->supplementStart=prior->supplementStart;
            fixed->supplement=prior->supplement;
            if(prior->rawCode==fixed->rawCode && prior->text==committed_)
                fixed->boundary=prior->boundary;
        }
        if(!fixed->boundary)for(const auto& candidate:result_->candidates) {
            if(!starts(candidate.text,committed_))continue;
            auto b=candidate.boundary;
            while(b && b->rawLength>committedRaw_)b=b->previous;
            if(b && b->rawLength==committedRaw_ && b->textLength==static_cast<int>(committed_.size())){
                fixed->boundary=b;break;
            }
        }
        if(!fixed->boundary) {
            // An incomplete tail can have no menu. Preserve the known end
            // without inventing internal cuts for cross-boundary learning.
            auto end=std::make_shared<SentencePathBoundary>();
            end->rawLength=committedRaw_;
            end->textLength=static_cast<int>(committed_.size());
            end->actualCode=fixed->rawCode;
            fixed->boundary=end;
        }
        locks_.assign(1,std::move(fixed));
    } else locks_.clear();
    tabPending_=false;learningBaseline_.reset();pendingLearning_.clear();readyLearning_.clear();
    resources_=resources;hasResult_=false;result_=std::make_shared<SentenceDecodeResult>();edited();
}
std::optional<SentenceDecodeTicket> SentenceSession::request() const {
    if(!active())return {};
    return SentenceDecodeTicket{identity_,generation_,resources_,raw_,committed_,activeLock(),committedRaw_};
}
bool SentenceSession::matches(const SentenceDecodeTicket& ticket) const {
    return active() && ticket.session==identity_ && ticket.generation==generation_ && ticket.resources==resources_ &&
        ticket.raw==raw_ && ticket.requiredPrefix==committed_ && ticket.lockedPrefix==activeLock() && ticket.committedRaw==committedRaw_;
}
bool SentenceSession::current() const {
    return active() && hasResult_ && appliedGeneration_==generation_ && resultResources_==resources_ && result_->rawCode==raw_;
}
bool SentenceSession::apply(const SentenceDecodeTicket& ticket,SentenceDecodeResult result) {
    if(!matches(ticket) || current())return false;
    // Failure/empty results must still consume the request generation. Raw
    // identity retains original casing; the decoder normalizes only lookup.
    result.rawCode=ticket.raw;
    bool implicit=continuation_ && !std::any_of(raw_.begin(),raw_.end(),[](char16_t c){return unicode::isDecimalDigit(c) || c==u';' || c==u'\'';});
    auto& list=result.candidates;
    list.erase(std::remove_if(list.begin(),list.end(),[&](const SentenceCandidate& c){
        // Segmented paths already passed the decoder's duplicate-single,
        // optimal-code and word-rank rules. Do not discard them merely because
        // an earlier segment was automatically committed (e.g. 反 + 刍).
        // With duplicate singles disabled the decoder emits no such implicit
        // paths. Whole-input non-first edges remain hidden on continuation.
        const bool segmented=c.boundary && c.boundary->previous && c.boundary->previous->textLength>0;
        return !starts(c.text,committed_) || (implicit && c.maxLexiconRank>1 && !segmented);
    }),list.end());
    result_=std::make_shared<SentenceDecodeResult>(std::move(result));appliedGeneration_=generation_;resultResources_=resources_;hasResult_=true;selected_=0;return true;
}
void SentenceSession::moveSelection(int delta,int pageSize,bool tab) {
    if(tab && !tabPending_ && current() && !result_->candidates.empty())learningBaseline_=result_->candidates.front();
    if(tab)tabPending_=true;
    resetEmptyCodePending();
    suspended_=true;
    int count=std::min(static_cast<int>(result_->candidates.size()),std::clamp(pageSize,1,10));
    if(count>0)selected_=((selected_+delta)%count+count)%count;
}
std::u16string SentenceSession::liveRaw() const {return raw_.substr(committedRaw_);}
std::u16string SentenceSession::candidateText(int index) const {
    if(!current() || index<0 || index>=static_cast<int>(result_->candidates.size()) || resultResources_!=resources_)return {};
    const auto& text=result_->candidates[index].text;
    return starts(text,committed_)?text.substr(committed_.size()):std::u16string{};
}
std::optional<std::u16string> SentenceSession::commitCandidate(int index) {
    // The adapter must wait for the current generation before selection.
    if(!current() || index<0 || index>=static_cast<int>(result_->candidates.size()))return {};
    captureLearning(index);
    auto chosen=result_->candidates[index];auto events=learningThrough(chosen.text,static_cast<int>(raw_.size()));
    auto text=candidateText(index);clear();readyLearning_=std::move(events);return text;
}
std::u16string SentenceSession::commitWithSuffix(std::u16string_view suffix) {
    auto text=current() && selected_<static_cast<int>(result_->candidates.size())?candidateText(selected_):liveRaw();
    std::vector<SentenceLearningEvent> events;
    if(current() && selected_<static_cast<int>(result_->candidates.size())) {
        captureLearning(selected_);const auto chosen=result_->candidates[selected_];
        events=learningThrough(chosen.text,static_cast<int>(raw_.size()));
    }
    text+=suffix;clear();readyLearning_=std::move(events);return text;
}
std::u16string SentenceSession::commitRaw(bool clearOnly) {auto text=clearOnly?std::u16string{}:liveRaw();clear();return text;}
std::optional<std::u16string> SentenceSession::commitPrefix(std::u16string_view text,int rawLength) {
    if(!current() || rawLength<=committedRaw_ || rawLength>static_cast<int>(raw_.size()) ||
        text.size()<=committed_.size() || !starts(text,committed_))return {};
    bool boundary=false;
    for(const auto& c:result_->candidates)if(starts(c.text,text))for(auto b=c.boundary;b;b=b->previous)
        if(b->rawLength==rawLength && b->textLength==static_cast<int>(text.size()))boundary=true;
    if(!boundary)return {};
    return applyPrefix(text,rawLength);
}
std::u16string SentenceSession::applyPrefix(std::u16string_view text,int rawLength) {
    auto events=learningThrough(text,rawLength);readyLearning_.insert(readyLearning_.end(),events.begin(),events.end());
    auto commit=std::u16string(text.substr(committed_.size()));committed_=text;committedRaw_=rawLength;
    auto filtered=std::make_shared<SentenceDecodeResult>(*result_);
    auto& list=filtered->candidates;list.erase(std::remove_if(list.begin(),list.end(),[&](const SentenceCandidate& c){return !starts(c.text,committed_);}),list.end());
    result_=std::move(filtered);selected_=0;return commit;
}
std::optional<std::u16string> SentenceSession::tryAutoCommit(bool enabled,int minimumRetained,
    const SentencePathQueries& queries,int liveCursor) {
    SentenceAutoCommitInput input;
    input.liveCursor=liveCursor;
    input.enabled=enabled;input.suspended=suspended_;input.matchingLexicon=hasResult_ && resultResources_==resources_;
    input.raw=raw_;input.committedText=committed_;input.committedRaw=committedRaw_;
    input.lastAutoCommitRaw=lastAutoCommitRaw_;input.configuredRetained=minimumRetained;
    input.minimumCharacters=minimumCommitCharacters_;
    input.competingBoundaryEnd=queries.competingBoundaryEnd;
    auto decision=autoCommit_.evaluate(input,*result_);if(!decision)return {};
    const bool wasCurrent=current();
    auto commit=applyPrefix(decision->text,decision->rawLength);
    lastAutoCommitRaw_=decision->rawLength;continuation_=false;
    ++generation_;if(wasCurrent)appliedGeneration_=generation_;
    return commit;
}
void SentenceSession::resetEmptyCodePending(){emptyCodePending_.reset();}
void SentenceSession::resetAutomaticState(){autoCommit_.reset();resetEmptyCodePending();}
std::optional<std::u16string> SentenceSession::appendAutomatic(char16_t code,bool enabled,int minimumRetained,
    const SentencePathQueries& queries) {
    if(raw_.size()-committedRaw_>=128)return {};
    const auto normalized=static_cast<char16_t>(code==0x0130?code:unicode::toLower(code));
    const bool letter=inputCodeToken(normalized);
    const bool confirm=tabPending_ && letter;
    if(confirm)captureLearning(selected_);tabPending_=false;
    if(confirm && current() && selected_<static_cast<int>(result_->candidates.size())) {
        const auto selected=result_->candidates[selected_];
        if(selected.boundary && selected.boundary->rawLength>committedRaw_ &&
            selected.boundary->rawLength<=static_cast<int>(raw_.size())) {
            std::optional<std::u16string> commit;
            if(enabled) {
                auto events=learningThrough(selected.text,selected.boundary->rawLength);
                readyLearning_.insert(readyLearning_.end(),events.begin(),events.end());
                commit=selected.text.substr(committed_.size());committed_=selected.text;
                committedRaw_=lastAutoCommitRaw_=selected.boundary->rawLength;
                compactCommitted(selected.boundary);
            } else {
                auto lock=std::make_shared<SentenceLockedPrefix>();
                lock->rawCode=raw_.substr(0,selected.boundary->rawLength);
                lock->text=selected.text;lock->boundary=selected.boundary;
                if(auto prior=activeLock()) {
                    lock->supplementStart=prior->supplementStart;
                    lock->supplement=prior->supplement;
                }
                locks_.push_back(std::move(lock));
            }
            continuation_=suspended_=false;resetAutomaticState();
            if(!enabled) {
                auto fixed=std::make_shared<SentenceDecodeResult>();fixed->rawCode=result_->rawCode;fixed->candidates={selected};result_=std::move(fixed);
            }
            append(normalized);return commit;
        }
    }
    if(!enabled){resetAutomaticState();append(normalized);return {};}
    std::optional<EmptyCodePending> captured;
    // Empty-code is still model-only: a learned generation may influence menu
    // ordering, but it cannot authorize this one-generation shortcut.
    if(letter && !result_->learningAffected && !emptyCodePending_ && !suspended_ && current()) {
        const bool explicitSelection=std::any_of(raw_.begin(),raw_.end(),[](char16_t c){
            return unicode::isDecimalDigit(c) || c==u';' || c==u'\'';
        });
        std::vector<const SentenceCandidate*> eligible;
        // Legal duplicate singles must compete in both uniqueness and confidence,
        // even while a whole-input candidate list is ordered by lexicon rank.
        for(const auto& c:result_->confidencePool())
            if(starts(c.text,committed_) && (explicitSelection || c.maxLexiconRank<=1 || c.eligibleDuplicateSinglePath))eligible.push_back(&c);
        // Hidden candidates contribute probability, but cannot be selected by
        // the empty-code shortcut when the current menu exposes no such text.
        if(!eligible.empty() && std::any_of(result_->candidates.begin(),result_->candidates.end(),
            [&](const auto& c){return c.text==eligible.front()->text;})) {
            const auto& top=*eligible.front();bool strong=eligible.size()==1 && !result_->earlyCommitEvidence.confidenceTruncated;
            const auto& evidence=result_->earlyCommitEvidence;
            if(!strong && !evidence.confidenceTruncated && !evidence.prefixes.empty() &&
               top.text==result_->candidates.front().text) {
                double maximum=eligible.front()->confidenceScore;
                for(auto c:eligible)maximum=std::max(maximum,c->confidenceScore);
                double total=0;for(auto c:eligible)total+=std::exp(c->confidenceScore-maximum);
                strong=total>0 && std::exp(top.confidenceScore-maximum)/total>=.99999;
            }
            if(strong && top.text.size()>committed_.size() && starts(top.text,committed_) &&
               static_cast<int>(wordTextElements(std::u16string_view(top.text).substr(committed_.size())).size())>=minimumCommitCharacters_) {
                int lastStart=top.boundary && top.boundary->previous?top.boundary->previous->rawLength:0;
                captured=EmptyCodePending{top.text,committed_,static_cast<int>(raw_.size()),lastStart,eligible.size()==1};
            }
        }
    }
    const bool hadCurrentResult=current();
    if(!letter)resetEmptyCodePending();
    append(normalized);
    // A rebase invalidated the captured candidate's absolute offsets.
    if(hadCurrentResult && !hasResult_)return {};
    if(letter && (emptyCodePending_ || captured)) {
        if(!queries.complete || !queries.properPrefix)resetEmptyCodePending();
        else if(queries.complete(raw_,committed_,{},false,activeLock().get()))resetEmptyCodePending();
        else {
            if(!emptyCodePending_)emptyCodePending_=std::move(captured);
            const auto& pending=*emptyCodePending_;
            if(pending.committed!=committed_ || pending.baseRawLength<0 ||
               pending.baseRawLength>=static_cast<int>(raw_.size()) || pending.lastSegmentStart<0 ||
               pending.lastSegmentStart>=static_cast<int>(raw_.size()))resetEmptyCodePending();
            else {
                const int targetElements=static_cast<int>(
                    wordTextElements(std::u16string_view(pending.text).substr(pending.committed.size())).size());
                int protectedBoundary=pending.baseRawLength;
                if(queries.competingBoundaryEnd)protectedBoundary=std::max(
                    protectedBoundary,queries.competingBoundaryEnd(
                        raw_,committedRaw_,pending.baseRawLength,targetElements));
                if(!queries.properPrefix(std::u16string_view(raw_).substr(pending.lastSegmentStart)) &&
                   (minimumRetained<=0 || static_cast<int>(raw_.size())-protectedBoundary>=minimumRetained)) {
                    if(pending.uniqueness && queries.complete(
                        std::u16string_view(raw_).substr(0,pending.baseRawLength),
                        pending.committed,pending.text,true,activeLock().get()))resetEmptyCodePending();
                    else {
                        auto commit=applyPrefix(pending.text,pending.baseRawLength);
                        lastAutoCommitRaw_=pending.baseRawLength;continuation_=true;suspended_=false;
                        resetAutomaticState();++generation_;
                        return commit;
                    }
                }
            }
        }
    }
    // Do not feed a stale result back to the policy for each queued key.
    // The next completed decode checks the entire append gap.
    if(!hadCurrentResult)return {};
    return tryAutoCommit(enabled,minimumRetained,queries);
}
std::vector<SentenceLearningEvent> SentenceSession::takeLearning() {
    auto result=std::move(readyLearning_);readyLearning_.clear();return result;
}
void SentenceSession::captureLearning(int index) {
    if(!current() || result_->learningMode.empty() ||
       index<0 || index>=static_cast<int>(result_->candidates.size()))return;
    // A direct click/selection-key commit is the same explicit feedback as a
    // confirmed Tab selection. Ordinary first-candidate use creates no event.
    if(!tabPending_ || !learningBaseline_) {
        if(index<=0)return;
        learningBaseline_=result_->candidates.front();tabPending_=true;
    }
    const auto chosen=result_->candidates[index];
    const auto exact=[](const SentenceCandidate& c) {
        return (c.source&SentenceSourceDirect)!=0 || c.source==SentenceSourceComposed;
    };
    if(!exact(*learningBaseline_) || !exact(chosen)) {learningBaseline_.reset();return;}
    const SentenceCandidate* before=&*learningBaseline_;
    if((before->source&SentenceSourceDirect) && (chosen.source&SentenceSourceDirect)) {
        // Preserve Direct/Direct table order. A crossed Composed opponent still
        // authorizes ordinary cross-source learning even with a Direct first item.
        before=nullptr;
        for(int i=0;i<index;++i) {
            const auto& ahead=result_->candidates[i];
            if(ahead.source==SentenceSourceComposed && (!before || ahead.finalScore>before->finalScore))
                before=&ahead;
        }
        if(!before){learningBaseline_.reset();return;}
    }
    auto boundaries=[](const SentenceCandidate& candidate) {
        std::vector<SentenceLearningBoundary> result;
        std::vector<std::u16string> actualEdges;
        for(auto b=candidate.boundary;b;b=b->previous) {
            result.push_back({b->rawLength,b->textLength,{}});
            actualEdges.push_back(b->actualCode);
        }
        std::reverse(result.begin(),result.end());
        std::reverse(actualEdges.begin(),actualEdges.end());
        std::u16string actualCode;
        for(std::size_t index=0;index<result.size();++index) {
            actualCode+=actualEdges[index];
            result[index].actualCode=actualCode;
        }
        return result;
    };
    int floor=std::max(committedRaw_,activeLock()?static_cast<int>(activeLock()->rawCode.size()):0);
    const auto beforeBoundaries=boundaries(*before),chosenBoundaries=boundaries(chosen);
    auto events=sentenceLearningSelectionEvents(raw_,before->text,chosen.text,beforeBoundaries,chosenBoundaries,
        floor,result_->learningMode,result_->learningSnapshot,
        [supplement=result_->supplemental](std::u16string_view text){return supplement && supplement->contains(text);});
    sentenceLearningPlanLevels(events,result_->learningSnapshot,raw_,before->text,chosen.text,
        beforeBoundaries,chosenBoundaries,before->finalScore-before->learningScore,
        chosen.finalScore-chosen.learningScore);
    for(auto& e:events)pendingLearning_.push_back(std::move(e));
    learningBaseline_.reset();
}

std::vector<SentenceLearningEvent> SentenceSession::learningThrough(std::u16string_view text,int rawEnd) {
    std::vector<SentenceLearningEvent> result;
    auto i=pendingLearning_.begin();
    while(i!=pendingLearning_.end()) {
        if(i->rawEnd>rawEnd){++i;continue;}
        if(!learningLegacyPairMode(i->mode) && i->textEnd<=static_cast<int>(text.size()) &&
           text.substr(i->textStart,i->textEnd-i->textStart)==i->text)
            result.push_back(*i);
        i=pendingLearning_.erase(i);
    }
    return result;
}
std::u16string SentenceSession::displayCode() const {
    auto live=liveRaw();if(!current() || result_->candidates.empty())return live;
    int index=selected_<static_cast<int>(result_->candidates.size())?selected_:0;
    auto segmented=result_->candidates[index].segmentedCode;if(segmented.empty())return live;
    std::size_t rawIndex=0;for(auto& c:segmented)if(c!=u' ' && rawIndex<raw_.size())c=raw_[rawIndex++];
    if(raw_==result_->rawCode){}
    else if(starts(raw_,result_->rawCode))segmented+=raw_.substr(result_->rawCode.size());
    else if(starts(result_->rawCode,raw_)) {
        std::size_t i=0,n=0;
        for(;i<segmented.size() && n<raw_.size();++i)if(segmented[i]!=u' ') {
            if(segmented[i]!=raw_[n++])return live;
        }
        if(n!=raw_.size())return live;segmented.resize(i);
    }else return live;
    if(committedRaw_) {auto tail=trimAfter(segmented,committedRaw_);return tail.empty() && !live.empty()?live:tail;}
    return segmented;
}
}
