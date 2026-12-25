package com.koreanlearning.admin;

import com.koreanlearning.common.ApiFailure;
import com.koreanlearning.common.Page;
import com.koreanlearning.security.FirebaseIdentity;
import com.koreanlearning.user.UserAccount;
import com.koreanlearning.user.UserService;
import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.ZoneOffset;
import java.util.HashMap;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

@Service
class AdminService {

    private static final ZoneId REPORT_ZONE = ZoneId.of("Asia/Ho_Chi_Minh");

    private final UserService users;
    private final AdminAudit audit;
    private final AdminDashboardRepository dashboard;
    private final Clock clock;

    AdminService(UserService users, AdminAudit audit, AdminDashboardRepository dashboard, Clock clock) {
        this.users = users;
        this.audit = audit;
        this.dashboard = dashboard;
        this.clock = clock;
    }

    UserAccount requireStaff(FirebaseIdentity identity) {
        return users.requireStaff(identity);
    }

    Page<UserAccount> listUsers(FirebaseIdentity identity, String query, int page, int size) {
        requireAdmin(identity);
        return users.search(query, page, size);
    }

    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    AdminDashboard dashboard(FirebaseIdentity identity, int days, int page, int size) {
        requireAdmin(identity);
        if (days != 1 && days != 7 && days != 30) {
            throw new ApiFailure(HttpStatus.BAD_REQUEST, "INVALID_DASHBOARD_PERIOD",
                    "Chọn báo cáo hôm nay, 7 ngày hoặc 30 ngày.");
        }
        long offset = Page.offset(page, size);
        var now = clock.instant().atOffset(ZoneOffset.UTC);
        var to = now.atZoneSameInstant(REPORT_ZONE).toLocalDate();
        var from = to.minusDays(days - 1L);
        var start = from.atStartOfDay(REPORT_ZONE).toOffsetDateTime();
        var totals = dashboard.totals(start, now, REPORT_ZONE.getId());
        var overview = totals.stream().filter(row -> row.date() == null).findFirst().orElseThrow().toOverview();
        var byDate = new HashMap<LocalDate, AdminDashboard.Day>();
        totals.stream().filter(row -> row.date() != null).forEach(row -> byDate.put(row.date(), row.toDay()));
        var timeline = from.datesUntil(to.plusDays(1))
                .map(date -> byDate.getOrDefault(date, new AdminDashboard.Day(date, 0, 0, 0, 0, 0))).toList();
        var ranking = dashboard.ranking(start, now, REPORT_ZONE.getId(), size, offset);
        return new AdminDashboard(REPORT_ZONE.getId(), from, to, overview, timeline,
                new Page<>(ranking, page, size, overview.activeLearners()));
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
