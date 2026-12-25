package com.koreanlearning.ai;

import static com.koreanlearning.ai.TutorDtos.*;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.learning.LearningImportService;
import com.koreanlearning.learning.WordSuggestion;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;
import java.util.UUID;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

@Service
class TutorService {
    private static final Duration TURN_LEASE = Duration.ofMinutes(2);

    private record Work(Conversation conversation, List<AiService.TutorLine> history, UUID attempt, Turn existing) {}

    private final TutorRepository repo;
    private final AiService ai;
    private final UserService users;
    private final DeckService decks;
    private final LearningImportService imports;
    private final TransactionTemplate tx;
    private final Clock clock;
    private final int retentionDays;

    TutorService(TutorRepository repo,AiService ai,UserService users,DeckService decks,LearningImportService imports,
                 TransactionTemplate tx,Clock clock,@Value("${app.phase3.tutor-retention-days:30}") int retentionDays) {
        this.repo=repo;
        this.ai=ai;
        this.users=users;
        this.decks=decks;
        this.imports=imports;
        this.tx=tx;
        this.clock=clock;
        this.retentionDays=Math.clamp(retentionDays,1,90);
    }

    Page<Conversation> list(FirebaseIdentity who, int page, int size) {
        return repo.list(users.active(who).id(),clock.instant(),page,size);
    }

    @Transactional
    Conversation create(FirebaseIdentity who, Create input) {
        UUID owner=users.active(who).id();
        UUID id=repo.create(owner,input,WordSuggestion.text(input.title(),100,true),retention());
        return state(owner,id,false).conversation();
    }

    @Transactional
    Conversation rename(FirebaseIdentity who, UUID id, Rename input) {
        UUID owner=users.active(who).id();
        state(owner,id,true);
        repo.rename(id,WordSuggestion.text(input.title(),100,true),retention());
        return state(owner,id,false).conversation();
    }

    @Transactional(readOnly=true)
    Detail detail(FirebaseIdentity who, UUID id) {
        var current=state(users.active(who).id(),id,false);
        return new Detail(current.conversation(),repo.messages(id));
    }

    Turn send(FirebaseIdentity who, UUID id, Send input) {
        UUID owner=users.active(who).id();
        String text=WordSuggestion.text(input.text(),1500,true);
        Work work=Objects.requireNonNull(tx.execute(status -> claim(owner,id,input,text)));
        if (work.existing()!=null) return work.existing();
        var conversation=work.conversation();
        final AiService.TutorReply reply;
        try {
            reply=ai.tutor(owner,work.attempt(),conversation.level().name(),conversation.scenario().name(),work.history(),
                    input.consent());
        } catch (ApiFailure error) {
            tx.executeWithoutResult(status -> repo.finish(id,work.attempt(),input.requestId(),null,error.code()));
            throw error;
        }
        return tx.execute(status -> {
            state(owner,id,true);
            if (!repo.finish(id,work.attempt(),input.requestId(),reply,null)) throw busy();
            return new Turn(input.requestId(),Status.READY,repo.turn(id,input.requestId(),"TUTOR").orElseThrow());
        });
    }

    private Work claim(UUID owner, UUID id, Send input, String text) {
        var current=state(owner,id,true);
        var request=input.requestId();
        var existing=repo.turn(id,request,"USER");
        if (existing.isPresent() && !existing.get().text().equals(text)) {
            throw new ApiFailure(HttpStatus.CONFLICT,"AI_REQUEST_CHANGED","Mã gửi đã dùng cho nội dung khác.");
        }
        var answer=repo.turn(id,request,"TUTOR");
        if (answer.isPresent()) return new Work(null,null,null,new Turn(request,Status.READY,answer.get()));
        if (current.activeRequest()!=null) {
            if (current.startedAt().isAfter(clock.instant().minus(TURN_LEASE))) {
                if (current.activeRequest().equals(request)) {
                    return new Work(null,null,null,new Turn(request,Status.PENDING,null));
                }
                throw busy();
            }
            repo.finish(id,current.attemptId(),current.activeRequest(),null,"AI_INTERRUPTED");
        }
        ai.requireConsent(input.consent());
        var lines=new ArrayList<>(repo.context(id));
        lines.add(new AiService.TutorLine("USER",text));
        UUID attempt=UUID.randomUUID();
        repo.claim(id,request,attempt,text,clock.instant(),retention());
        return new Work(current.conversation(),List.copyOf(lines),attempt,null);
    }

    @Transactional
    LearningImportService.Result saveWord(FirebaseIdentity who,UUID id,UUID message,SaveWord input) {
        state(users.active(who).id(),id,true);
        var reply=repo.message(id,message).orElseThrow(TutorService::missing);
        if (input.index()>=reply.suggestions().size()) throw missing();
        var original=reply.suggestions().get(input.index());
        var reviewed=input.edited()==null ? original : input.edited().checked();
        if (!reviewed.surface().equals(original.surface())) throw invalid("Hãy giữ nguyên từ được gợi ý khi lưu.");
        record WordImport(UUID message, int index, WordSuggestion word, LearningImportService.Target target) {}
        return imports.saveWithRomanization(who,id,input.requestId(),new WordImport(message,input.index(),reviewed,input.target()),
                List.of(reviewed),input.target());
    }

    AiService.QuizDraft quiz(FirebaseIdentity who,Quiz input) {
        UUID user=users.active(who).id();
        var prompts=decks.studyPrompts(who,input.deckId()).stream()
                .map(card -> new AiService.QuizCard(card.front(),card.back())).distinct().toList();
        if (prompts.size()<input.count()) throw invalid("Bộ thẻ cần đủ thẻ khác nhau để tạo số câu yêu cầu.");
        return ai.quiz(user,UUID.randomUUID(),prompts,input.count(),input.consent());
    }

    @Transactional
    void delete(FirebaseIdentity who,UUID id) {
        state(users.active(who).id(),id,true);
        repo.delete(id);
    }

    @Scheduled(fixedDelayString="${app.phase3.cleanup-ms:60000}")
    @Transactional
    void prune() {
        Instant now=clock.instant();
        repo.expire(now,now.minus(TURN_LEASE),now.minus(Duration.ofDays(90)));
    }

    private TutorRepository.State state(UUID owner, UUID id, boolean lock) {
        return repo.get(owner,id,clock.instant(),lock).orElseThrow(TutorService::missing);
    }

    private Instant retention() { return clock.instant().plus(Duration.ofDays(retentionDays)); }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"TUTOR_NOT_FOUND","Không tìm thấy hội thoại hoặc gợi ý.");
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"INVALID_TUTOR_INPUT",message);
    }

    private static ApiFailure busy() {
        return new ApiFailure(HttpStatus.CONFLICT,"TUTOR_BUSY","Gia sư đang xử lý một tin nhắn trong hội thoại.");
    }
}
