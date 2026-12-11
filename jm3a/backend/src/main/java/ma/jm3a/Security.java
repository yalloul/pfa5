package ma.jm3a;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpStatus;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.Authentication;
import org.springframework.security.oauth2.core.*;
import org.springframework.security.oauth2.jwt.*;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.AnonymousAuthenticationFilter;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.server.ResponseStatusException;
import org.springframework.web.bind.annotation.*;

@Configuration
class Security {
    @Bean
    SecurityFilterChain filters(HttpSecurity http, @Value("${jm3a.internal-token}") String token) throws Exception {
        return http.csrf(csrf -> csrf.disable())
            .sessionManagement(s -> s.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
            .addFilterBefore(new InternalAccess(token), AnonymousAuthenticationFilter.class)
            .authorizeHttpRequests(auth -> auth
                .requestMatchers("/actuator/health/**", "/internal/**").permitAll()
                .requestMatchers(org.springframework.http.HttpMethod.GET, "/api/catalog/products", "/api/orders/slots/**").permitAll()
                .anyRequest().authenticated())
            .oauth2ResourceServer(o -> o.jwt(jwt -> {}))
            .build();
    }

    @Bean
    JwtDecoder jwtDecoder(@Value("${jm3a.keycloak-issuer}") String issuer,
                          @Value("${jm3a.keycloak-jwks}") String jwks) {
        var decoder = NimbusJwtDecoder.withJwkSetUri(jwks).build();
        OAuth2TokenValidator<Jwt> client = jwt -> "jm3a-app".equals(jwt.getClaimAsString("azp"))
            ? OAuth2TokenValidatorResult.success()
            : OAuth2TokenValidatorResult.failure(new OAuth2Error("invalid_token","Client OIDC inattendu",null));
        decoder.setJwtValidator(new DelegatingOAuth2TokenValidator<>(JwtValidators.createDefaultWithIssuer(issuer),client));
        return decoder;
    }

    static String require(Authentication auth, String... allowed) {
        if (auth == null || !(auth.getPrincipal() instanceof Jwt jwt)) throw Errors.unauthorized();
        Map<String,Object> realm = jwt.getClaimAsMap("realm_access");
        Collection<?> roles = realm != null && realm.get("roles") instanceof Collection<?> list ? list : List.of();
        for (String role : allowed) if (roles.contains(role)) return jwt.getSubject();
        throw Errors.forbidden();
    }

    static boolean is(Authentication auth, String role) {
        try { require(auth, role); return true; }
        catch (ResponseStatusException e) { return false; }
    }

    private static class InternalAccess extends OncePerRequestFilter {
        private final byte[] expected;
        InternalAccess(String token) { expected = token.getBytes(StandardCharsets.UTF_8); }
        @Override protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response,
                                                    FilterChain chain) throws IOException, ServletException {
            if (request.getServletPath().startsWith("/internal/")) {
                String value = request.getHeader("X-Jm3a-Service");
                if (value == null || !MessageDigest.isEqual(expected, value.getBytes(StandardCharsets.UTF_8))) {
                    response.sendError(403);
                    return;
                }
            }
            chain.doFilter(request,response);
        }
    }
}

@RestControllerAdvice
class Errors {
    static ResponseStatusException bad(String m) { return new ResponseStatusException(HttpStatus.BAD_REQUEST,m); }
    static ResponseStatusException conflict(String m) { return new ResponseStatusException(HttpStatus.CONFLICT,m); }
    static ResponseStatusException missing(String m) { return new ResponseStatusException(HttpStatus.NOT_FOUND,m); }
    static ResponseStatusException unavailable() { return new ResponseStatusException(HttpStatus.SERVICE_UNAVAILABLE,"Service temporairement indisponible. Réessayez."); }
    static ResponseStatusException forbidden() { return new ResponseStatusException(HttpStatus.FORBIDDEN,"Accès refusé."); }
    static ResponseStatusException unauthorized() { return new ResponseStatusException(HttpStatus.UNAUTHORIZED,"Connectez-vous."); }

    @ExceptionHandler(ResponseStatusException.class)
    org.springframework.http.ResponseEntity<Map<String,String>> response(ResponseStatusException error) {
        return org.springframework.http.ResponseEntity.status(error.getStatusCode()).body(Map.of("message",error.getReason()));
    }
    @ExceptionHandler({org.springframework.http.converter.HttpMessageNotReadableException.class,
                      org.springframework.web.method.annotation.MethodArgumentTypeMismatchException.class})
    org.springframework.http.ResponseEntity<Map<String,String>> malformed() {
        return org.springframework.http.ResponseEntity.badRequest().body(Map.of("message","Les données envoyées sont invalides."));
    }

    static String text(String value, int max, String label) {
        if (value == null || value.isBlank() || value.strip().length()>max) throw bad(label+" invalide.");
        return value.strip();
    }
}
