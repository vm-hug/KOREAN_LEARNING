package com.koreanlearning.media;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserService;
import java.io.IOException;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.multipart.MultipartFile;

@Service
public class MediaService {

    private static final Logger LOGGER = LoggerFactory.getLogger(MediaService.class);
    private final MediaRepository assets;
    private final UserService users;
    private final MediaStorageConfig.StorageProviders providers;
    private final TransactionTemplate transactions;

    MediaService(MediaRepository assets, UserService users, MediaStorageConfig.StorageProviders providers,
                 TransactionTemplate transactions) {
        this.assets = assets;
        this.users = users;
        this.providers = providers;
        this.transactions = transactions;
    }

    MediaAsset upload(FirebaseIdentity identity, MediaAsset.Purpose purpose, MultipartFile file) {
        UUID owner = (purpose == MediaAsset.Purpose.WORD_ILLUSTRATION
                ? users.requireStaff(identity) : users.active(identity)).id();
        String format = ImageValidation.format(file);
        UUID id = UUID.randomUUID();
        var asset = new MediaAsset(id, owner, "korean-learning/" + owner + "/" + id, format,
                file.getSize(), purpose, providers.selected(), MediaAsset.Status.PENDING);
        MediaStorage storage = storage(asset);
        assets.insert(asset);
        try (var input = file.getInputStream()) {
            return assets.activate(id, storage.upload(asset, input));
        } catch (IOException | RuntimeException error) {
            try {
                storage.delete(asset);
                assets.status(id, MediaAsset.Status.FAILED);
            } catch (IOException | RuntimeException cleanupError) {
                LOGGER.warn("Media upload cleanup failed for asset {}", id);
            }
            throw providerFailure(asset, error);
        }
    }

    MediaAsset get(FirebaseIdentity identity, UUID id) {
        return requireAvailable(owned(id, users.active(identity).id(), false));
    }

    byte[] read(MediaAsset asset) {
        try {
            return storage(asset).read(asset);
        } catch (IOException | RuntimeException error) {
            throw providerFailure(asset, error);
        }
    }

    public void requireOwnedDeckCover(UUID owner, UUID id) {
        var asset = requireAvailable(owned(id, owner, true));
        if (asset.purpose() != MediaAsset.Purpose.DECK_COVER) {
            throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "WRONG_MEDIA_PURPOSE", "Ảnh này không dùng làm ảnh bìa.");
        }
    }

    public CoverImage readAuthorizedDeckCover(UUID id) {
        var asset = requireAvailable(assets.findDeckCover(id).orElseThrow(MediaService::notFound));
        return new CoverImage(asset.contentType(), read(asset));
    }

    public record CoverImage(String type, byte[] content) {}

    public void requireOwnedWordIllustration(UUID owner, UUID id) {
        var asset = requireAvailable(owned(id, owner, true));
        if (asset.purpose() != MediaAsset.Purpose.WORD_ILLUSTRATION) {
            throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "WRONG_MEDIA_PURPOSE", "Hãy chọn ảnh minh hoạ từ vựng.");
        }
    }

    public CoverImage readAuthorizedWordIllustration(UUID id) {
        var asset = requireAvailable(assets.findWordIllustration(id).orElseThrow(MediaService::notFound));
        return new CoverImage(asset.contentType(), read(asset));
    }

    public void setAvatar(FirebaseIdentity identity, UUID id) {
        UUID owner = users.active(identity).id();
        transactions.executeWithoutResult(status -> {
            if (id != null) {
                MediaAsset asset = requireAvailable(owned(id, owner, true));
                if (asset.purpose() != MediaAsset.Purpose.AVATAR) {
                    throw new ApiFailure(HttpStatus.UNPROCESSABLE_ENTITY, "WRONG_MEDIA_PURPOSE", "Ảnh này không dùng làm avatar.");
                }
            }
            users.setAvatar(owner, id);
        });
    }

    void delete(FirebaseIdentity identity, UUID id) {
        UUID owner = users.active(identity).id();
        MediaAsset asset = transactions.execute(transaction -> {
            MediaAsset record = owned(id, owner, true);
            if (record.status() == MediaAsset.Status.DELETED || record.status() == MediaAsset.Status.FAILED) {
                return null;
            }
            if (record.status() == MediaAsset.Status.PENDING || users.isAvatarInUse(record.id())
                    || assets.isDeckCoverInUse(record.id()) || assets.isWordIllustrationInUse(record.id())) {
                throw new ApiFailure(HttpStatus.CONFLICT, "MEDIA_IN_USE", "Hãy gỡ ảnh khỏi nội dung đang sử dụng trước khi xóa.");
            }
            assets.status(id, MediaAsset.Status.DELETING);
            return record;
        });
        if (asset == null) {
            return;
        }
        try {
            storage(asset).delete(asset);
        } catch (IOException | RuntimeException error) {
            throw providerFailure(asset, error);
        }
        assets.status(id, MediaAsset.Status.DELETED);
    }

    private MediaAsset owned(UUID id, UUID owner, boolean lock) {
        return assets.findOwned(id, owner, lock).orElseThrow(MediaService::notFound);
    }

    private static MediaAsset requireAvailable(MediaAsset asset) {
        if (asset.status() != MediaAsset.Status.ACTIVE) {
            throw notFound();
        }
        return asset;
    }

    private MediaStorage storage(MediaAsset asset) {
        MediaStorage storage = providers.providers().get(asset.provider());
        if (storage == null) {
            throw new ApiFailure(HttpStatus.SERVICE_UNAVAILABLE, "MEDIA_PROVIDER_UNAVAILABLE", "Dịch vụ ảnh chưa được cấu hình.");
        }
        return storage;
    }

    private static ApiFailure providerFailure(MediaAsset asset, Exception error) {
        LOGGER.warn("Media provider {} failed for asset {} ({})", asset.provider(), asset.id(), error.getClass().getSimpleName());
        return new ApiFailure(HttpStatus.BAD_GATEWAY, "MEDIA_PROVIDER_ERROR", "Dịch vụ ảnh gặp lỗi. Vui lòng thử lại.");
    }

    private static ApiFailure notFound() {
        return new ApiFailure(HttpStatus.NOT_FOUND, "MEDIA_NOT_FOUND", "Không tìm thấy ảnh.");
    }
}
