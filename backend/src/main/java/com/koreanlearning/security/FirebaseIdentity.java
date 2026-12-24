package com.koreanlearning.security;

public record FirebaseIdentity(String uid, String email, boolean emailVerified) {}
