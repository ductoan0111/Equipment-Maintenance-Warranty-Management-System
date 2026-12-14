package vn.maintenance.ticket;

import java.time.Clock;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class TicketClockConfig {
    @Bean public Clock ticketClock() { return Clock.systemUTC(); }
}
