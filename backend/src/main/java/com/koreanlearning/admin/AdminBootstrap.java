package com.koreanlearning.admin;

import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.UserRecord;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.ApplicationArguments;
import org.springframework.boot.ApplicationRunner;
import org.springframework.stereotype.Component;

@Component
class AdminBootstrap implements ApplicationRunner {

    private static final Logger LOGGER = LoggerFactory.getLogger(AdminBootstrap.class);
    private final String uid;
    private final FirebaseAuth firebase;
    private final AdminService admin;

    AdminBootstrap(@Value("${app.admin.bootstrap-uid}") String uid, FirebaseAuth firebase, AdminService admin) {
        this.uid = uid;
        this.firebase = firebase;
        this.admin = admin;
    }

    @Override
    public void run(ApplicationArguments arguments) throws Exception {
        if (uid.isBlank()) {
            return;
        }
        UserRecord account = firebase.getUser(uid);
        if (account.isDisabled() || !account.isEmailVerified()) {
            throw new IllegalStateException("ADMIN_BOOTSTRAP_UID must identify an enabled Firebase account with a verified email.");
        }
        if (admin.bootstrap(account.getUid())) {
            LOGGER.info("First administrator created. Remove ADMIN_BOOTSTRAP_UID from the environment.");
        } else {
            LOGGER.info("An active administrator already exists. Bootstrap did not change access.");
        }
    }
}
