package vn.maintenance;

import java.time.LocalDate;
import java.util.List;

public final class Session4Demo {
    private record WarrantyExample(
            Asset asset, LocalDate receivedDate, WarrantyStatus expected) {
    }

    public static void main(String[] args) {
        LocalDate receivedDate = LocalDate.of(2026, 12, 8);
        List<WarrantyExample> examples = List.of(
                new WarrantyExample(
                        new Asset("PC-001", "May tinh con bao hanh", LocalDate.of(2026, 12, 9)),
                        receivedDate, WarrantyStatus.ACTIVE),
                new WarrantyExample(
                        new Asset("PC-002", "May tinh het bao hanh", LocalDate.of(2026, 12, 7)),
                        receivedDate, WarrantyStatus.EXPIRED),
                new WarrantyExample(
                        new Asset("PC-003", "May tinh het han hom nay", receivedDate),
                        receivedDate, WarrantyStatus.ACTIVE),
                new WarrantyExample(
                        new Asset("PC-004", "May tinh thieu ho so", null),
                        receivedDate, WarrantyStatus.UNKNOWN),
                new WarrantyExample(
                        new Asset("PC-005", "May tinh kiem tra phieu cu", LocalDate.of(2025, 12, 31)),
                        LocalDate.of(2025, 12, 30), WarrantyStatus.ACTIVE));

        for (WarrantyExample example : examples) {
            WarrantyStatus actual = example.asset().checkWarranty(example.receivedDate());
            System.out.printf("%s | received=%s | end=%s | expected=%s | actual=%s%n",
                    example.asset().getCode(), example.receivedDate(),
                    example.asset().getWarrantyEndDate(), example.expected(), actual);
            if (actual != example.expected()) {
                throw new AssertionError("Sai ket qua bao hanh cho " + example.asset().getCode());
            }
        }

        // Kiem tra ngay nhan phieu thieu, ke ca khi ho so bao hanh cung thieu.
        for (Asset asset : List.of(examples.get(0).asset(), examples.get(3).asset())) {
            try {
                asset.checkWarranty(null);
                throw new AssertionError("Phai tu choi ngay nhan phieu thieu");
            } catch (NullPointerException expected) {
                System.out.printf("%s | missing received date | %s%n",
                        asset.getCode(), expected.getMessage());
            }
        }

        TicketStatus ticketStatus = TicketStatus.NEW;
        System.out.println("Trang thai phieu moi: " + ticketStatus);
        System.out.println("PASS: 7/7 warranty checks.");
    }
}
