package com.koreanlearning.admin;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserService;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class AdminService {

    private final UserService users;
    private final AdminAudit audit;

    AdminService(UserService users, AdminAudit audit) {
        this.users = users;
        this.audit = audit;
    }

    UserAccount requireStaff(FirebaseIdentity identity) {
        return users.requireStaff(identity);
    }

    Page<UserAccount> listUsers(FirebaseIdentity identity, String query, int page, int size) {
        requireAdmin(identity);
        return users.search(query, page, size);
    }

    @Transactional
    UserAccount updateAccess(FirebaseIdentity identity, UUID id, UserAccount.Role role, UserAccount.Status status) {
        requireAdmin(identity);
        UserService.AccessChange change = users.changeAccess(identity, id, role, status);
        if (!change.before().equals(change.after())) {
            audit.record(change.actor().id(), "CHANGE_USER_ACCESS", change.before(), change.after());
        }
        return change.after();
    }

    Page<AdminAudit.AuditEvent> audit(FirebaseIdentity identity, int page, int size) {
        requireAdmin(identity);
        return audit.list(page, size);
    }

    @Transactional
    boolean bootstrap(String uid) {
        UserAccount account = users.bootstrapAdmin(uid);
        if (account == null) {
            return false;
        }
        audit.record(account.id(), "BOOTSTRAP_ADMIN", null, account);
        return true;
    }

    private void requireAdmin(FirebaseIdentity identity) {
        if (requireStaff(identity).role() != UserAccount.Role.ADMIN) {
            throw ApiFailure.forbidden();
        }
    }
}
