package com.koreanlearning.review;

import static com.koreanlearning.review.ReviewDtos.*;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.deck.DeckService;
import com.koreanlearning.review.ReviewScheduler.Rating;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import jakarta.validation.constraints.*;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import org.springframework.dao.DuplicateKeyException;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class OfflineReviewService {
    private static final int PACK_SIZE = 30;
    private static final Duration UPLOAD_GRACE = Duration.ofDays(30);
    private static final Duration CLOCK_SKEW = Duration.ofMinutes(2);

    record Download(@NotNull UUID deckId) {}
    record Pack(UUID id, UUID deckId, String title, int deckVersion, boolean premium,
                Instant issuedAt, Instant expiresAt, List<Card> cards) {}
    record Status(Instant expiresAt) {}
    record Event(@NotNull UUID eventId, @NotNull UUID cardId, @NotNull Rating rating,
                 @NotNull @Min(0) Integer baseVersion, @NotNull Instant clientCreatedAt,
                 @Min(0) @Max(300000) Integer durationMs) {}

    private final ReviewRepository repo;
    private final ReviewService review;
    private final ReviewScheduler scheduler;
    private final UserService users;
    private final DeckService decks;
    private final Clock clock;

    OfflineReviewService(ReviewRepository repo, ReviewService review, ReviewScheduler scheduler,
                         UserService users, DeckService decks, Clock clock) {
        this.repo=repo;
        this.review=review;
        this.scheduler=scheduler;
        this.users=users;
        this.decks=decks;
        this.clock=clock;
    }

    @Transactional
    Pack download(FirebaseIdentity identity, Download input) {
        UUID user=users.active(identity).id();
        repo.lockUser(user);
        Instant now=clock.instant();
        var deck=decks.offlineAccess(user,input.deckId(),now);
        var cards=repo.queue(user,input.deckId(),now,review.newRemaining(identity,user,now),PACK_SIZE,false,"");
        if (cards.isEmpty()) {
            throw new ApiFailure(HttpStatus.CONFLICT,"EMPTY_REVIEW_QUEUE","Bộ thẻ chưa có thẻ đến hạn hoặc thẻ mới để tải.");
        }
        UUID id=repo.startOffline(user,input.deckId(),now,deck.version(),deck.expiresAt());
        repo.addCards(id,cards);
        return new Pack(id,input.deckId(),deck.title(),deck.version(),deck.premium(),now,deck.expiresAt(),cards);
    }

    @Transactional(readOnly = true)
    Status status(FirebaseIdentity identity, UUID id) {
        UUID user=users.active(identity).id();
        var pack=repo.offlinePack(user,id).orElseThrow(OfflineReviewService::missing);
        Instant now=clock.instant();
        checkAccess(user,pack,now);
        if (!now.isBefore(pack.expires())) {
            throw conflict("Gói học đã hết hạn. Hãy tải lại khi có mạng.");
        }
        return new Status(pack.expires());
    }

    @Transactional
    Result sync(FirebaseIdentity identity, UUID id, Event input) {
        UUID user=users.active(identity).id();
        repo.lockUser(user);
        var pack=repo.offlinePack(user,id).orElseThrow(OfflineReviewService::missing);
        Instant clientCreated=input.clientCreatedAt().truncatedTo(ChronoUnit.MICROS);
        var previous=repo.existing(user,input.eventId());
        if (previous.isPresent()) {
            var event=previous.get();
            if (event.session().equals(id) && event.result().cardId().equals(input.cardId())
                    && event.previousVersion()==input.baseVersion() && event.rating()==input.rating()
                    && clientCreated.equals(event.clientCreatedAt())) {
                return event.result();
            }
            throw conflict("Mã lượt ôn đã được dùng với nội dung khác.");
        }
        Instant now=clock.instant();
        checkAccess(user,pack,now);
        if (clientCreated.isBefore(pack.issued().minus(CLOCK_SKEW))
                || clientCreated.isAfter(now.plus(CLOCK_SKEW))
                || !clientCreated.isBefore(pack.expires())
                || now.isAfter(pack.expires().plus(UPLOAD_GRACE))) {
            throw conflict("Lượt ôn nằm ngoài thời hạn được cấp cho gói.");
        }
        if (repo.offlineBaseVersion(id,input.cardId()).filter(version -> version.equals(input.baseVersion())).isEmpty()
                || repo.eligible(user,pack.deck(),input.cardId()).isEmpty()) {
            throw conflict("Thẻ hoặc phiên bản thẻ không thuộc gói đã tải.");
        }
        var before=repo.progress(user,input.cardId());
        if (before.version()!=input.baseVersion() || repo.alreadyRated(id,input.cardId())) {
            throw conflict("Thẻ đã được cập nhật. Hãy tải gói mới để ôn theo tiến độ trên máy chủ.");
        }
        if (before.version()==0 && review.newRemaining(identity,user,now)<=0) {
            throw new ApiFailure(HttpStatus.TOO_MANY_REQUESTS,"OFFLINE_NEW_LIMIT",
                    "Đã đạt hạn mức thẻ mới hôm nay. Lượt ôn vẫn có thể đồng bộ vào ngày sau.");
        }
        var next=scheduler.next(before,input.rating(),now);
        try {
            repo.writeProgress(user,input.cardId(),next,now);
            var rating=new RatingInput(id,input.cardId(),input.rating(),input.eventId(),input.baseVersion(),input.durationMs());
            repo.log(user,rating,before,next,now,input.durationMs()==null ? 0 : input.durationMs(),clientCreated);
        } catch (DuplicateKeyException error) {
            throw conflict("Lượt ôn đã được ghi từ một yêu cầu khác.");
        }
        return new Result(input.eventId(),input.cardId(),next.state(),next.due(),next.interval(),next.version());
    }

    private void checkAccess(UUID user, ReviewRepository.OfflinePack pack, Instant now) {
        var deck=decks.offlineAccess(user,pack.deck(),now);
        if (pack.version()!=deck.version()) throw conflict("Bộ thẻ đã thay đổi. Hãy tải lại phiên bản mới.");
    }

    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"OFFLINE_NOT_FOUND","Gói ôn offline không còn khả dụng.");
    }

    private static ApiFailure conflict(String message) {
        return new ApiFailure(HttpStatus.CONFLICT,"OFFLINE_REVIEW_CONFLICT",message);
    }
}
