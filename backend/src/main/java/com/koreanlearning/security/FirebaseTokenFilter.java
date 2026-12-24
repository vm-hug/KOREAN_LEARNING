package com.koreanlearning.security;

import com.google.firebase.auth.AuthErrorCode;
import com.google.firebase.auth.FirebaseAuth;
import com.google.firebase.auth.FirebaseAuthException;
import com.google.firebase.auth.FirebaseToken;
import com.koreanlearning.common.ApiErrors;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.List;
import org.springframework.http.HttpHeaders;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

final class FirebaseTokenFilter extends OncePerRequestFilter {

    private final FirebaseAuth firebase;
    private final ApiErrors errors;

    FirebaseTokenFilter(FirebaseAuth firebase, ApiErrors errors) {
        this.firebase = firebase;
        this.errors = errors;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (header == null) {
            chain.doFilter(request, response);
            return;
        }
        if (header.length() <= 7 || !header.regionMatches(true, 0, "Bearer ", 0, 7)) {
            errors.authenticationRequired(response);
            return;
        }

        FirebaseToken token;
        try {
            boolean privileged = request.getServletPath().startsWith("/api/v1/admin/");
            token = firebase.verifyIdToken(header.substring(7), privileged);
        } catch (FirebaseAuthException error) {
            if (error.getAuthErrorCode() == AuthErrorCode.CERTIFICATE_FETCH_FAILED) {
                response.sendError(HttpServletResponse.SC_SERVICE_UNAVAILABLE);
                return;
            }
            errors.authenticationRequired(response);
            return;
        } catch (IllegalArgumentException error) {
            errors.authenticationRequired(response);
            return;
        }
        var identity = new FirebaseIdentity(token.getUid(), token.getEmail(), token.isEmailVerified());
        var authentication = UsernamePasswordAuthenticationToken.authenticated(identity, null, List.of());
        SecurityContextHolder.getContext().setAuthentication(authentication);
        chain.doFilter(request, response);
    }
}
