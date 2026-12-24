package com.koreanlearning.reminder;

import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.*;

@RestController
@RequestMapping("/api/v1")
class ReminderController {

    private final ReminderService reminders;
    ReminderController(ReminderService reminders) { this.reminders=reminders; }

    @GetMapping("/reminders")
    List<ReminderService.View> reminders(@AuthenticationPrincipal FirebaseIdentity who) { return reminders.list(who); }
    @PostMapping("/reminders")
    @ResponseStatus(HttpStatus.CREATED)
    ReminderService.View create(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody ReminderService.Write input) {
        return reminders.save(who,null,input);
    }
    @PatchMapping("/reminders/{id}")
    ReminderService.View edit(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id,
                              @Valid @RequestBody ReminderService.Write input) { return reminders.save(who,id,input); }
    @DeleteMapping("/reminders/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void remove(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { reminders.remove(who,id); }

    @GetMapping("/reminders/preferences")
    ReminderService.Settings preferences(@AuthenticationPrincipal FirebaseIdentity who) { return reminders.settings(who); }
    @PutMapping("/reminders/preferences")
    ReminderService.Settings settings(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody ReminderService.Settings input) {
        return reminders.updateSettings(who,input);
    }

    @GetMapping("/me/notifications")
    List<ReminderRepository.Notification> inbox(@AuthenticationPrincipal FirebaseIdentity who) { return reminders.inbox(who); }
    @PostMapping("/me/devices")
    Map<String,UUID> device(@AuthenticationPrincipal FirebaseIdentity who,@Valid @RequestBody ReminderService.Device input) {
        return Map.of("id",reminders.register(who,input));
    }
    @DeleteMapping("/me/devices/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void deactivate(@AuthenticationPrincipal FirebaseIdentity who,@PathVariable UUID id) { reminders.unregister(who,id); }
}
