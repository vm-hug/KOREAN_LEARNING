package com.koreanlearning.user;

import java.time.Instant;
import java.util.UUID;

public record UserAccount(
        UUID id, String firebaseUid, String email, String displayName, Role role, Status status, Level level,
        UUID avatarMediaId, Instant createdAt) {

    public enum Role { USER, CONTENT_MANAGER, ADMIN }

    public enum Status { ACTIVE, SUSPENDED }

    public enum Level { BEGINNER, INTERMEDIATE, ADVANCED }
}
