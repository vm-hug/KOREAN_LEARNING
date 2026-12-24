package com.koreanlearning.common;

import com.koreanlearning.user.UserAccount.Role;

public enum Publication {
    DRAFT, IN_REVIEW, PUBLISHED, ARCHIVED;

    public void checkTransition(Publication next, Role actor) {
        if (next == this) {
            return;
        }
        if (actor == Role.ADMIN) {
            return;
        }
        if (actor == Role.CONTENT_MANAGER
                && (this == DRAFT && (next == IN_REVIEW || next == ARCHIVED)
                    || this == IN_REVIEW && next == DRAFT)) {
            return;
        }
        throw ApiFailure.forbidden();
    }
}
