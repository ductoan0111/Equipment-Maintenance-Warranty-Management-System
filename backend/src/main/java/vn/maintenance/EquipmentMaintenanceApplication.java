package vn.maintenance;

import org.springframework.boot.SpringApplication;
import org.springframework.boot.autoconfigure.SpringBootApplication;
import java.util.TimeZone;

@SpringBootApplication
public class EquipmentMaintenanceApplication {
    public static void main(String[] args) {
        // Use a portable server timezone before PostgreSQL JDBC opens connections.
        TimeZone.setDefault(TimeZone.getTimeZone("UTC"));
        SpringApplication.run(EquipmentMaintenanceApplication.class, args);
    }
}
