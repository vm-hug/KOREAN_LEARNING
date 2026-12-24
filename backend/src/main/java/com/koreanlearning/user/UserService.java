package com.koreanlearning.user;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import java.time.ZoneId;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class UserService {

    private final UserRepository users;

    UserService(UserRepository users) {
        this.users = users;
    }

    @Transactional
    public UserAccount sync(FirebaseIdentity identity) {
        UserAccount account = requireActive(users.sync(identity));
        users.ensureSettings(account.id());
        return account;
    }

    public UserAccount active(FirebaseIdentity identity) {
        return requireActive(users.findByUid(identity.uid())
                .orElseThrow(() -> new ApiFailure(HttpStatus.CONFLICT, "ACCOUNT_NOT_SYNCED", "Hãy đồng bộ hồ sơ trước.")));
    }

    public UserAccount requireStaff(FirebaseIdentity identity) {
        UserAccount account = active(identity);
        if (account.role() == UserAccount.Role.USER || !identity.emailVerified()) {
            throw ApiFailure.forbidden();
        }
        return account;
    }

    public UserAccount updateProfile(FirebaseIdentity identity, String displayName, UserAccount.Level level) {
        if (displayName != null && displayName.isBlank()) {
            throw new ApiFailure(HttpStatus.BAD_REQUEST, "INVALID_NAME", "Tên hiển thị không được để trống.");
        }
        return users.updateProfile(active(identity).id(), displayName == null ? null : displayName.strip(), level);
    }

    public UserSettings settings(FirebaseIdentity identity) {
        return users.settings(active(identity).id());
    }

    public UserSettings updateSettings(FirebaseIdentity identity, Integer newLimit, Integer minutes, String timezone,
                                       Boolean reminders) {
        if (timezone != null && !ZoneId.getAvailableZoneIds().contains(timezone)) {
            throw new ApiFailure(HttpStatus.BAD_REQUEST, "INVALID_TIMEZONE", "Múi giờ IANA không hợp lệ.");
        }
        return users.updateSettings(active(identity).id(), newLimit, minutes, timezone, reminders);
    }

    public void setAvatar(UUID userId, UUID mediaId) {
        users.setAvatar(userId, mediaId);
    }

    public boolean isAvatarInUse(UUID mediaId) {
        return users.isAvatarInUse(mediaId);
    }

    public Page<UserAccount> search(String search, int page, int size) {
        return users.search(search, page, size);
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public AccessChange changeAccess(FirebaseIdentity actorIdentity, UUID targetId, UserAccount.Role newRole,
                                     UserAccount.Status newStatus) {
        users.lockRoleChanges();
        UserAccount actor = active(actorIdentity);
        if (actor.role() != UserAccount.Role.ADMIN) {
            throw ApiFailure.forbidden();
        }
        UserAccount before = users.findById(targetId)
                .orElseThrow(() -> new ApiFailure(HttpStatus.NOT_FOUND, "USER_NOT_FOUND", "Không tìm thấy tài khoản."));
        UserAccount.Role role = newRole == null ? before.role() : newRole;
        UserAccount.Status status = newStatus == null ? before.status() : newStatus;
        if (role == before.role() && status == before.status()) {
            return new AccessChange(actor, before, before);
        }
        if (actor.id().equals(targetId)) {
            throw new ApiFailure(HttpStatus.CONFLICT, "SELF_ACCESS_CHANGE", "Hãy nhờ một quản trị viên khác cập nhật quyền.");
        }
        return new AccessChange(actor, before, users.updateAccess(targetId, role, status));
    }

    @Transactional(propagation = Propagation.MANDATORY)
    public UserAccount bootstrapAdmin(String uid) {
        users.lockRoleChanges();
        if (users.activeAdminCount() > 0) {
            return null;
        }
        UserAccount account = active(new FirebaseIdentity(uid, null, true));
        return users.updateAccess(account.id(), UserAccount.Role.ADMIN, UserAccount.Status.ACTIVE);
    }

    private static UserAccount requireActive(UserAccount account) {
        if (account.status() != UserAccount.Status.ACTIVE) {
            throw new ApiFailure(HttpStatus.FORBIDDEN, "ACCOUNT_SUSPENDED", "Tài khoản đang bị tạm khóa.");
        }
        return account;
    }

    public record AccessChange(UserAccount actor, UserAccount before, UserAccount after) {}
}
