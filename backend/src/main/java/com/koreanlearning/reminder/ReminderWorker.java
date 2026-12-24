package com.koreanlearning.reminder;

import com.google.firebase.FirebaseApp;
import com.google.firebase.messaging.FirebaseMessaging;
import com.google.firebase.messaging.FirebaseMessagingException;
import com.google.firebase.messaging.MessagingErrorCode;
import com.google.firebase.messaging.MulticastMessage;
import com.google.firebase.messaging.Notification;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Objects;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionTemplate;

@Component
class ReminderWorker {

    private static final Logger LOG=LoggerFactory.getLogger(ReminderWorker.class);
    private static final Duration GRACE=Duration.ofMinutes(15);
    private static final String TITLE="Đến giờ học tiếng Hàn";
    private static final String BODY="Mở Học Hàn và ôn vài thẻ đã đến hạn.";

    private final ReminderRepository repo;
    private final TransactionTemplate transactions;
    private final Clock clock;
    private final FirebaseApp firebase;
    private final boolean enabled;
    private final boolean push;

    ReminderWorker(ReminderRepository repo,TransactionTemplate transactions,Clock clock,FirebaseApp firebase,
            @Value("${app.reminders.enabled:true}") boolean enabled,@Value("${app.reminders.push-enabled:true}") boolean push) {
        this.repo=repo;
        this.transactions=transactions;
        this.clock=clock;
        this.firebase=firebase;
        this.enabled=enabled;
        this.push=push && System.getenv("FIREBASE_AUTH_EMULATOR_HOST")==null;
    }

    @Scheduled(fixedDelayString="${app.reminders.poll-ms:30000}")
    void tick() {
        if (!enabled) return;
        Instant now=clock.instant();
        transactions.executeWithoutResult(tx -> {
            repo.expireClaims(now.minus(Duration.ofMinutes(10)),now);
            for (var item:repo.due(now)) {
                var r=item.schedule();
                var p=item.preferences();
                boolean sameSchedule=r.zone().equals(p.zone()) && Objects.equals(r.quietStart(),p.quietStart())
                        && Objects.equals(r.quietEnd(),p.quietEnd());
                if (sameSchedule && r.next()!=null && !r.next().isBefore(now.minus(GRACE)) && !r.next().isAfter(now)) {
                    repo.logOccurrence(r,now);
                }
                repo.update(ReminderService.reschedule(r,p,now));
            }
        });
        var deliveries=transactions.execute(tx -> repo.claim(now));
        for (var notification:Objects.requireNonNull(deliveries)) {
            String status=deliver(notification);
            repo.mark(notification.id(),status,clock.instant());
        }
    }

    private String deliver(ReminderRepository.Notification delivery) {
        if (!repo.canDeliver(delivery.id()) || delivery.when().isBefore(clock.instant().minus(GRACE))) return "SKIPPED";
        if (!push) return "IN_APP";
        var tokens=repo.tokens(delivery.user(),clock.instant().minus(Duration.ofDays(60)));
        if (tokens.isEmpty()) return "IN_APP";
        try {
            var message=MulticastMessage.builder().addAllFids(tokens.stream().map(ReminderRepository.Token::value).toList())
                    .setNotification(Notification.builder().setTitle(TITLE).setBody(BODY).build())
                    .putData("type","STUDY_REMINDER").build();
            var result=FirebaseMessaging.getInstance(firebase).sendEachForMulticast(message);
            for (int i=0;i<result.getResponses().size();i++) {
                var error=result.getResponses().get(i).getException();
                if (error!=null && error.getMessagingErrorCode()==MessagingErrorCode.UNREGISTERED) {
                    repo.deactivate(delivery.user(),tokens.get(i).id());
                }
            }
            if (result.getSuccessCount()==0) return "FAILED";
            return result.getFailureCount()==0 ? "SENT" : "PARTIAL";
        } catch (FirebaseMessagingException error) {
            LOG.warn("FCM delivery {} failed with {}",delivery.id(),error.getMessagingErrorCode());
            return "FAILED";
        }
    }
}
