package com.koreanlearning.reminder;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.reminder.ReminderRepository.Preferences;
import com.koreanlearning.reminder.ReminderRepository.Schedule;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import jakarta.validation.constraints.*;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;
import java.util.stream.IntStream;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class ReminderService {

    record Write(@NotNull LocalTime localTime,@NotNull @Size(min=1,max=7) List<@NotNull @Min(1) @Max(7) Integer> weekdays,
                 @NotNull Boolean enabled) {}
    record Settings(@NotNull Boolean enabled,LocalTime quietStart,LocalTime quietEnd) {}
    record View(UUID id,LocalTime localTime,List<Integer> weekdays,boolean enabled,String timezone,Instant nextRunAt) {}
    record Device(@NotBlank @Size(max=2048) String fid,@NotNull Platform platform) {}
    enum Platform { ANDROID, IOS, WEB }

    private final ReminderRepository repo;
    private final UserService users;
    private final Clock clock;
    ReminderService(ReminderRepository repo,UserService users,Clock clock) {
        this.repo=repo;
        this.users=users;
        this.clock=clock;
    }

    List<View> list(FirebaseIdentity who) {
        UUID user=users.active(who).id();
        var config=repo.preferences(user,false);
        Instant now=clock.instant();
        return repo.list(user).stream().map(r -> view(r,config,now)).toList();
    }

    Settings settings(FirebaseIdentity who) {
        var current=repo.preferences(users.active(who).id(),false);
        return new Settings(current.enabled(),current.quietStart(),current.quietEnd());
    }

    @Transactional
    Settings updateSettings(FirebaseIdentity who,Settings input) {
        if ((input.quietStart()==null)!=(input.quietEnd()==null)
                || input.quietStart()!=null && input.quietStart().equals(input.quietEnd())) {
            throw invalid("Hãy đặt hai giờ yên lặng khác nhau hoặc để trống cả hai.");
        }
        UUID user=users.active(who).id();
        var current=repo.preferences(user,true);
        var updated=new Preferences(input.enabled(),current.zone(),input.quietStart(),input.quietEnd());
        repo.updatePreferences(user,updated);
        Instant now=clock.instant();
        if (!current.equals(updated)) {
            repo.list(user).forEach(r -> repo.update(reschedule(r,updated,now)));
        }
        return input;
    }

    @Transactional
    View save(FirebaseIdentity who,UUID id,Write patch) {
        UUID user=users.active(who).id();
        var config=repo.preferences(user,true);
        if (id==null) {
            if (repo.list(user).size()>=20) throw invalid("Tối đa 20 lịch nhắc.");
        } else {
            repo.byId(user,id,true).orElseThrow(ReminderService::missing);
        }
        int days=0;
        for (int weekday:patch.weekdays()) days|=1 << (weekday-1);
        Instant now=clock.instant();
        var reminder=reschedule(new Schedule(id==null ? UUID.randomUUID() : id,user,patch.localTime(),days,
                patch.enabled(),null,config.zone(),config.quietStart(),config.quietEnd()),config,now);
        if (id==null) repo.insert(reminder); else repo.update(reminder);
        return view(reminder,config,now);
    }

    void remove(FirebaseIdentity who,UUID id) { repo.remove(users.active(who).id(),id); }

    UUID register(FirebaseIdentity who,Device device) {
        return repo.register(users.active(who).id(),device.fid(),device.platform().name(),clock.instant());
    }

    void unregister(FirebaseIdentity who,UUID id) { repo.deactivate(users.active(who).id(),id); }

    List<ReminderRepository.Notification> inbox(FirebaseIdentity who) { return repo.inbox(users.active(who).id()); }

    static Schedule reschedule(Schedule reminder,Preferences config,Instant now) {
        Instant next=reminder.enabled() && config.enabled()
                ? ReminderSchedule.next(now,config.zone(),reminder.time(),reminder.days(),config.quietStart(),config.quietEnd())
                : null;
        return new Schedule(reminder.id(),reminder.user(),reminder.time(),reminder.days(),reminder.enabled(),next,
                config.zone(),config.quietStart(),config.quietEnd());
    }

    private static View view(Schedule r,Preferences config,Instant now) {
        Instant next=r.enabled() && config.enabled() ? ReminderSchedule.next(now,config.zone(),r.time(),r.days(),
                config.quietStart(),config.quietEnd()) : null;
        List<Integer> days=IntStream.rangeClosed(1,7).filter(n -> (r.days() & (1<<(n-1)))!=0).boxed().toList();
        return new View(r.id(),r.time(),days,r.enabled(),config.zone().getId(),next);
    }

    private static ApiFailure invalid(String reason) {
        return new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY,"INVALID_REMINDER",reason);
    }
    private static ApiFailure missing() {
        return new ApiFailure(HttpStatus.NOT_FOUND,"REMINDER_NOT_FOUND","Không tìm thấy lịch nhắc.");
    }
}
