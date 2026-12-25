package com.koreanlearning.review;

import static com.koreanlearning.review.ReviewDtos.*;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import java.time.Clock;
import java.time.DayOfWeek;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.temporal.TemporalAdjusters;
import java.util.List;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class ReviewService {

    private final ReviewRepository repo;
    private final ReviewScheduler scheduler;
    private final UserService users;
    private final DeckService decks;
    private final Clock clock;

    ReviewService(ReviewRepository repo, ReviewScheduler scheduler, UserService users, DeckService decks, Clock clock) {
        this.repo=repo;
        this.scheduler=scheduler;
        this.users=users;
        this.decks=decks;
        this.clock=clock;
    }

    Queue queue(FirebaseIdentity identity, UUID deck, int limit) {
        UUID user=users.active(identity).id();
        checkDeck(user,deck);
        Instant now=clock.instant();
        int remaining=newRemaining(identity,user,now);
        int size=limit(limit);
        var counts=repo.count(user,deck,now);
        return new Queue(repo.queue(user,deck,now,remaining,size,false,""),counts.due(),Math.min(counts.fresh(),remaining),
                         remaining,repo.active(user).orElse(null));
    }

    @Transactional
    Session start(FirebaseIdentity identity, Start input) {
        UUID user=users.active(identity).id();
        repo.lockUser(user);
        var existing=repo.active(user);
        if (existing.isPresent()) return session(user,existing.get());
        if (input.deckId()!=null && input.mistakeCardId()!=null) throw invalid("Hãy chọn bộ thẻ hoặc thẻ quên.");
        checkDeck(user,input.deckId());
        Instant now=clock.instant();
        List<Card> cards;
        if (input.mistakeCardId()!=null) {
            Card card=repo.eligible(user,null,input.mistakeCardId())
                    .filter(c -> repo.wasForgotten(user,c.cardId())).orElseThrow(ReviewService::notFound);
            cards=List.of(card);
        } else {
            cards=repo.queue(user,input.deckId(),now,newRemaining(identity,user,now),
                    input.limit()==null ? 30 : limit(input.limit()),input.order()==Order.SHUFFLED,direction(input.direction()));
        }
        if (cards.isEmpty()) throw new ApiFailure(HttpStatus.CONFLICT,"EMPTY_REVIEW_QUEUE","Hiện chưa có thẻ phù hợp để ôn.");
        UUID id=repo.start(user,input.deckId(),input.mistakeCardId()==null ? "QUEUE" : "MISTAKE",now);
        repo.addCards(id,cards);
        return session(user,id);
    }

    Session current(FirebaseIdentity identity, UUID session) {
        return session(users.active(identity).id(),session);
    }

    @Transactional
    Session finish(FirebaseIdentity identity, UUID session) {
        UUID user=users.active(identity).id();
        repo.lockUser(user);
        repo.session(user,session).orElseThrow(ReviewService::notFound);
        repo.complete(session,clock.instant());
        return session(user,session);
    }

    @Transactional
    Result rate(FirebaseIdentity identity, RatingInput input) {
        UUID user=users.active(identity).id();
        repo.lockUser(user);
        var duplicate=repo.existing(user,input.eventId());
        if (duplicate.isPresent()) {
            var review=duplicate.get();
            if (review.clientCreatedAt()!=null || !review.session().equals(input.sessionId()) || !review.result().cardId().equals(input.cardId())
                    || review.rating()!=input.rating() || review.previousVersion()!=input.baseVersion()) {
                throw conflict("Mã đánh giá đã dùng cho thao tác khác.");
            }
            return review.result();
        }
        var session=repo.session(user,input.sessionId()).orElseThrow(ReviewService::notFound);
        if (session.ended()!=null) throw conflict("Phiên ôn đã kết thúc.");
        checkDeck(user,session.deck());
        if (!repo.contains(session.id(),input.cardId())
                || repo.eligible(user,session.deck(),input.cardId()).isEmpty()) throw notFound();
        if (repo.alreadyRated(session.id(),input.cardId())) throw conflict("Thẻ đã được đánh giá trong phiên này.");
        var before=repo.progress(user,input.cardId());
        if (before.version()!=input.baseVersion()) throw conflict("Tiến độ thẻ đã thay đổi. Hãy tải lại phiên ôn.");
        Instant now=clock.instant();
        long elapsed=Math.max(0,Duration.between(repo.lastActivity(session.id(),session.started()),now).toMillis());
        long duration=Math.min(elapsed,input.durationMs()==null ? 0 : input.durationMs());
        var next=scheduler.next(before,input.rating(),now);
        try {
            repo.writeProgress(user,input.cardId(),next,now);
            repo.log(user,input,before,next,now,duration);
        } catch (DuplicateKeyException error) {
            throw conflict("Đánh giá đã được ghi từ một yêu cầu khác.");
        }
        return new Result(input.eventId(),input.cardId(),next.state(),next.due(),next.interval(),next.version());
    }

    Statistics stats(FirebaseIdentity identity, Period period) {
        UUID user=users.active(identity).id();
        var settings=users.settings(identity);
        ZoneId zone=ZoneId.of(settings.timezone());
        Instant now=clock.instant();
        LocalDate today=LocalDate.ofInstant(now,zone);
        LocalDate tomorrow=today.plusDays(1);
        LocalDate from=switch (period) {
            case DAY -> today;
            case WEEK -> today.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY));
            case MONTH -> today.withDayOfMonth(1);
        };
        Instant until=tomorrow.atStartOfDay(zone).toInstant();
        var days=repo.activity(user,settings.timezone(),from.atStartOfDay(zone).toInstant(),until);
        var todayActivity=days.stream().filter(d -> d.date().equals(today)).findFirst()
                .orElse(new Activity(today,0,0,0,0,0));
        var counts=repo.count(user,null,now);
        int remaining=Math.max(0,settings.dailyNewLimit()-repo.newReviewed(user,today.atStartOfDay(zone).toInstant(),until));
        LocalDate expected=today;
        int streak=0;
        for (var date:repo.studiedDays(user,settings.timezone())) {
            if (streak==0 && date.equals(today.minusDays(1))) expected=date;
            if (!date.equals(expected)) break;
            streak++;
            expected=expected.minusDays(1);
        }
        return new Statistics(period,settings.timezone(),from,today,todayActivity.reviewed(),todayActivity.durationSeconds(),
                counts.due(),Math.min(counts.fresh(),remaining),settings.dailyNewLimit(),settings.dailyMinutesGoal(),
                repo.mastered(user),streak,days);
    }

    Page<Mistake> mistakes(FirebaseIdentity identity, int page, int size) {
        UUID user=users.active(identity).id();
        return new Page<>(repo.mistakes(user,size,Page.offset(page,size)),page,size,repo.mistakeCount(user));
    }

    private Session session(UUID user, UUID id) {
        var row=repo.session(user,id).orElseThrow(ReviewService::notFound);
        List<Card> pending=row.ended()==null && (row.deck()==null || decks.canStudy(user,row.deck()))
                ? repo.pending(user,row.deck(),id) : List.of();
        return new Session(row.id(),row.deck(),row.mode(),row.started(),row.ended(),row.size(),pending,repo.summary(id));
    }

    int newRemaining(FirebaseIdentity identity, UUID user, Instant now) {
        var settings=users.settings(identity);
        var zone=ZoneId.of(settings.timezone());
        LocalDate day=LocalDate.ofInstant(now,zone);
        int seen=repo.newReviewed(user,day.atStartOfDay(zone).toInstant(),day.plusDays(1).atStartOfDay(zone).toInstant());
        return Math.max(0,settings.dailyNewLimit()-seen);
    }

    private void checkDeck(UUID user, UUID deck) {
        if (deck!=null && !decks.canStudy(user,deck)) throw notFound();
    }

    private static int limit(int value) {
        if (value<1 || value>50) throw invalid("Số thẻ mỗi phiên từ 1 đến 50.");
        return value;
    }

    private static String direction(String value) {
        if (value==null || value.isEmpty()) return "";
        if (!value.equals("KO_VI") && !value.equals("VI_KO")) throw invalid("Hướng thẻ chưa được hỗ trợ.");
        return value;
    }

    private static ApiFailure notFound() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"REVIEW_NOT_FOUND","Phiên, bộ hoặc thẻ ôn không còn khả dụng.");
    }

    private static ApiFailure conflict(String message) {
        return new ApiFailure(HttpStatus.CONFLICT,"REVIEW_CONFLICT",message);
    }

    private static ApiFailure invalid(String message) {
        return new ApiFailure(HttpStatus.BAD_REQUEST,"INVALID_REVIEW",message);
    }
}
