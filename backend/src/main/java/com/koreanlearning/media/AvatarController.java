package com.koreanlearning.media;

import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.ProfileResponse;
import com.koreanlearning.user.UserService;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

@RestController
class AvatarController {

    private final MediaService media;
    private final UserService users;

    AvatarController(MediaService media, UserService users) {
        this.media = media;
        this.users = users;
    }

    @PutMapping("/api/v1/me/avatar")
    ProfileResponse avatar(@AuthenticationPrincipal FirebaseIdentity identity, @RequestBody AvatarUpdate body) {
        media.setAvatar(identity, body.mediaId());
        return ProfileResponse.from(users.active(identity), identity.emailVerified());
    }

    record AvatarUpdate(UUID mediaId) {}
}
