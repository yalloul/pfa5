package ma.jm3a;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.UUID;
import org.slf4j.MDC;
import org.springframework.core.Ordered;
import org.springframework.core.annotation.Order;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

@Component
@Order(Ordered.HIGHEST_PRECEDENCE)
class RequestTrace extends OncePerRequestFilter {
    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
        throws IOException, ServletException {
        String forwarded = request.getHeader("X-Request-ID");
        String id = forwarded != null && forwarded.matches("[a-fA-F0-9-]{16,64}")
            ? forwarded : UUID.randomUUID().toString();
        response.setHeader("X-Request-ID", id);
        try (var scope = MDC.putCloseable("requestId", id)) {
            chain.doFilter(request, response);
        }
    }
}
