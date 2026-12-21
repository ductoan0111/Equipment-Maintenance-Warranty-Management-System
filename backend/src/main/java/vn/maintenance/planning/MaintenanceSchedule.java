package vn.maintenance.planning;

import java.time.LocalDate;

public final class MaintenanceSchedule {
    private MaintenanceSchedule() {}
    public static LocalDate next(LocalDate due, int intervalDays) {
        if (due == null || due.isBefore(LocalDate.of(2000,1,1)) || due.isAfter(LocalDate.of(9990,12,31))
                || intervalDays < 1 || intervalDays > 3650)
            throw new IllegalArgumentException("Ngày hạn từ 2000 đến 9990, chu kỳ từ 1 đến 3650 ngày.");
        return due.plusDays(intervalDays);
    }
}
