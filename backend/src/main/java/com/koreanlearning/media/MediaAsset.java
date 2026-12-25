package com.koreanlearning.media;

import java.util.UUID;

record MediaAsset(UUID id, UUID ownerId, String publicId, String format, long sizeBytes, Purpose purpose,
                  String provider, Status status) {
    enum Purpose { AVATAR, DECK_COVER, WORD_ILLUSTRATION }

    enum Status { PENDING, ACTIVE, DELETING, DELETED, FAILED }

    String contentType() {
        return format.equals("jpg") ? "image/jpeg" : "image/" + format;
    }
}
