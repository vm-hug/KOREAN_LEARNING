package com.koreanlearning.config;

import io.swagger.v3.oas.annotations.OpenAPIDefinition;
import io.swagger.v3.oas.annotations.info.Info;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.security.SecurityScheme;
import io.swagger.v3.oas.annotations.enums.SecuritySchemeType;
import org.springframework.context.annotation.Configuration;

@Configuration
@OpenAPIDefinition(
        info = @Info(title = "Korean Learning Platform", version = "v1"),
        security = @SecurityRequirement(name = "firebase"))
@SecurityScheme(name = "firebase", type = SecuritySchemeType.HTTP, scheme = "bearer", bearerFormat = "Firebase ID token")
public class OpenApiConfig {}
