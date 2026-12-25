package com.koreanlearning.admin;

import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import java.time.Instant;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@RestController
@RequestMapping("/api/v1/admin")
class AdminController {

    private final AdminService admin;

    AdminController(AdminService admin) {
        this.admin = admin;
    }

    @GetMapping("/session")
    StaffSession session(@AuthenticationPrincipal FirebaseIdentity identity) {
        UserAccount account = admin.requireStaff(identity);
        return new StaffSession(account.id(), account.email(), account.role());
    }

    @GetMapping("/dashboard")
    AdminDashboard dashboard(@AuthenticationPrincipal FirebaseIdentity identity,
                             @RequestParam(defaultValue = "7") int days,
                             @RequestParam(defaultValue = "0") int page,
                             @RequestParam(defaultValue = "10") int size) {
        return admin.dashboard(identity, days, page, size);
    }

    @GetMapping("/users")
    Page<ManagedUser> users(@AuthenticationPrincipal FirebaseIdentity identity, @RequestParam(defaultValue = "") String q,
                           @RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "20") int size) {
        Page<UserAccount> users = admin.listUsers(identity, q.strip(), page, size);
        return new Page<>(users.items().stream().map(ManagedUser::from).toList(), users.page(), users.size(), users.total());
    }

    @PatchMapping("/users/{id}")
    ManagedUser update(@AuthenticationPrincipal FirebaseIdentity identity, @PathVariable UUID id, @RequestBody AccessUpdate update) {
        return ManagedUser.from(admin.updateAccess(identity, id, update.role(), update.status()));
    }

    @GetMapping("/audit")
    Page<AdminAudit.AuditEvent> audit(@AuthenticationPrincipal FirebaseIdentity identity,
                                     @RequestParam(defaultValue = "0") int page, @RequestParam(defaultValue = "20") int size) {
        return admin.audit(identity, page, size);
    }

    record StaffSession(UUID id, String email, UserAccount.Role role) {}

    record AccessUpdate(UserAccount.Role role, UserAccount.Status status) {}

    record ManagedUser(UUID id, String email, String displayName, UserAccount.Role role, UserAccount.Status status,
                       Instant createdAt) {
        static ManagedUser from(UserAccount account) {
            return new ManagedUser(account.id(), account.email(), account.displayName(), account.role(),
                    account.status(), account.createdAt());
        }
    }
}
