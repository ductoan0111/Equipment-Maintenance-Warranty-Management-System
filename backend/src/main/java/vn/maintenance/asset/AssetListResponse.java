package vn.maintenance.asset;

import java.util.List;

public record AssetListResponse(List<AssetResponse> items, int page, int size,
                                long totalElements, int totalPages) {}
