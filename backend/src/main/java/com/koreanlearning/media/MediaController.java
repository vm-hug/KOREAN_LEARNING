package com.koreanlearning.media;

import com.koreanlearning.security.FirebaseIdentity;
import java.net.URI;
import java.util.UUID;
import org.springframework.http.CacheControl;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RequestPart;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.multipart.MultipartFile;

@RestController
@RequestMapping("/api/v1/media")
class MediaController {

    private final MediaService media;

    MediaController(MediaService media) {
        this.media = media;
    }

    @PostMapping(consumes = MediaType.MULTIPART_FORM_DATA_VALUE)
    ResponseEntity<MediaResponse> upload(@AuthenticationPrincipal FirebaseIdentity identity,
                                         @RequestParam MediaAsset.Purpose purpose,
                                         @RequestPart MultipartFile file) {
        MediaResponse body = MediaResponse.from(media.upload(identity, purpose, file));
        return ResponseEntity.created(URI.create("/api/v1/media/" + body.id())).body(body);
    }

    @GetMapping("/{id}")
    MediaResponse get(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        return MediaResponse.from(media.get(identity, id));
    }

    @GetMapping("/{id}/content")
    ResponseEntity<byte[]> content(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        MediaAsset asset = media.get(identity, id);
        return ResponseEntity.ok().cacheControl(CacheControl.noStore())
                .contentType(MediaType.parseMediaType(asset.contentType())).body(media.read(asset));
    }

    @DeleteMapping("/{id}")
    ResponseEntity<Void> delete(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id) {
        media.delete(identity, id);
        return ResponseEntity.noContent().build();
    }

    record MediaResponse(UUID id, String contentType, long sizeBytes, MediaAsset.Purpose purpose,
                         String provider, String contentPath) {
        static MediaResponse from(MediaAsset asset) {
            return new MediaResponse(asset.id(), asset.contentType(), asset.sizeBytes(), asset.purpose(),
                    asset.provider(), "/api/v1/media/" + asset.id() + "/content");
        }
    }
}
