package com.koreanlearning.user;

import java.util.UUID;

public record ProfileResponse(UUID id, String email, boolean emailVerified, String displayName, UserAccount.Role role,
                              UserAccount.Level level, UUID avatarMediaId, boolean onboardingComplete) {

    public static ProfileResponse from(UserAccount account, boolean emailVerified) {
        return new ProfileResponse(account.id(), account.email(), emailVerified, account.displayName(),
                account.role(), account.level(), account.avatarMediaId(),
                account.level() != null && account.displayName() != null);
    }
}
