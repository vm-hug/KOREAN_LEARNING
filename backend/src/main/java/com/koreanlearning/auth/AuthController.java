package com.koreanlearning.auth;

import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.ProfileResponse;
import com.koreanlearning.user.UserService;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/auth")
class AuthController {

    private final UserService users;

    AuthController(UserService users) {
        this.users = users;
    }

    @PostMapping("/sync")
    ProfileResponse sync(@AuthenticationPrincipal FirebaseIdentity identity) {
        return ProfileResponse.from(users.sync(identity), identity.emailVerified());
    }
}
