package com.koreanlearning.user;

import com.koreanlearning.security.FirebaseIdentity;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.Size;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/me")
class ProfileController {

    private final UserService users;

    ProfileController(UserService users) {
        this.users = users;
    }

    @GetMapping
    ProfileResponse get(@AuthenticationPrincipal FirebaseIdentity identity) {
        return ProfileResponse.from(users.active(identity), identity.emailVerified());
    }

    @PatchMapping
    ProfileResponse update(@AuthenticationPrincipal FirebaseIdentity identity, @Valid @RequestBody ProfileUpdate body) {
        return ProfileResponse.from(users.updateProfile(identity, body.displayName(), body.level()), identity.emailVerified());
    }

    @GetMapping("/settings")
    UserSettings settings(@AuthenticationPrincipal FirebaseIdentity identity) {
        return users.settings(identity);
    }

    @PatchMapping("/settings")
    UserSettings updateSettings(@AuthenticationPrincipal FirebaseIdentity identity, @Valid @RequestBody SettingsUpdate body) {
        return users.updateSettings(identity, body.dailyNewLimit(), body.dailyMinutesGoal(), body.timezone(), body.remindersEnabled());
    }

    record ProfileUpdate(@Size(max = 80) String displayName, UserAccount.Level level) {}

    record SettingsUpdate(@Min(1) @Max(100) Integer dailyNewLimit, @Min(1) @Max(180) Integer dailyMinutesGoal,
                          @Size(max = 64) String timezone, Boolean remindersEnabled) {}
}
