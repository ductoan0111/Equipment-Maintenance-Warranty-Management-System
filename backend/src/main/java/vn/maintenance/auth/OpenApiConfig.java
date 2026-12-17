package vn.maintenance.auth;

import io.swagger.v3.oas.models.*;
import io.swagger.v3.oas.models.info.Info;
import io.swagger.v3.oas.models.media.*;
import io.swagger.v3.oas.models.responses.ApiResponse;
import io.swagger.v3.oas.models.security.*;
import java.util.List;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

@Configuration
public class OpenApiConfig {
    @Bean OpenAPI projectApi() {
        return new OpenAPI().info(new Info().title("Equipment Maintenance API")
            .version("month-1")
            .description("Mốc tháng 1: tài khoản, thiết bị và bảo hành. Đăng nhập tại /api/auth/login, sao chép accessToken vào Authorize (không thêm chữ Bearer). JWT có hạn 15 phút; không lưu token khi tải lại Swagger. TECH chỉ sửa phòng được giao, USER chỉ đọc. Các thao tác Try it out thay đổi database đang chạy; dùng thiết bị thử riêng."))
            .components(new Components().addSecuritySchemes("bearerAuth", new SecurityScheme()
                .type(SecurityScheme.Type.HTTP).scheme("bearer").bearerFormat("JWT")));
    }
    private ApiResponse error(String message) {
        return new ApiResponse().description(message).content(new Content().addMediaType("application/json",
            new MediaType().schema(new Schema<>().$ref("#/components/schemas/ApiError"))));
    }
    @Bean OpenApiCustomizer describeOperations() {
        return api -> {
            api.getComponents().addSchemas("ApiError", new ObjectSchema().addProperty("message", new StringSchema())
                .addProperty("fields", new ObjectSchema().additionalProperties(true)));
            api.getPaths().forEach((path, item) -> item.readOperationsMap().forEach((method, op) -> {
            boolean auth = path.startsWith("/api/auth/");
            boolean publicAuth = auth && !path.endsWith("/me");
            op.setTags(List.of(auth ? "Tài khoản" : path.startsWith("/api/tickets") ? "Phiếu sự cố" : path.endsWith("/warranty") ? "Bảo hành" : "Thiết bị và phòng"));
            op.setSecurity(publicAuth ? List.of() : List.of(new SecurityRequirement().addList("bearerAuth")));
            String action = method.name() + " " + path;
            String summary = switch (action) {
                case "POST /api/auth/register" -> "Đăng ký tài khoản USER";
                case "POST /api/auth/login" -> "Đăng nhập lấy JWT";
                case "GET /api/auth/me" -> "Xem tài khoản hiện tại";
                case "POST /api/auth/password-reset/request" -> "Yêu cầu liên kết đặt lại mật khẩu";
                case "POST /api/auth/password-reset/confirm" -> "Đặt mật khẩu mới bằng liên kết một lần";
                case "GET /api/assets" -> "Danh sách thiết bị, lọc và phân trang";
                case "POST /api/assets" -> "ADMIN tạo thiết bị";
                case "GET /api/assets/{id}" -> "Xem chi tiết thiết bị";
                case "PUT /api/assets/{id}" -> "ADMIN hoặc TECH cập nhật thiết bị";
                case "DELETE /api/assets/{id}" -> "ADMIN xóa mềm thiết bị";
                case "GET /api/assets/{id}/warranty" -> "Xem hồ sơ bảo hành";
                case "PUT /api/assets/{id}/warranty" -> "ADMIN hoặc TECH lưu hồ sơ bảo hành";
                case "GET /api/rooms" -> "Danh sách phòng, gồm phòng trống";
                case "POST /api/tickets" -> "Gửi báo hỏng thiết bị";
                case "GET /api/tickets/mine" -> "Phiếu của tài khoản đang đăng nhập";
                default -> action;
            };
            op.setSummary(summary);
            String description = publicAuth ? "Không yêu cầu JWT." : "Yêu cầu JWT hợp lệ. USER, TECH, ADMIN được đọc danh mục.";
            if (method == PathItem.HttpMethod.PUT && !auth)
                description = "ADMIN sửa mọi phòng; TECH chỉ sửa phòng được giao qua rooms.manager_id. Chuyển thiết bị cần quyền cả phòng nguồn và đích. USER bị 403.";
            if (action.equals("PUT /api/assets/{id}")) description += " Bắt buộc gửi version lấy từ GET chi tiết; phiên bản cũ trả 409. Sau khi sửa bảo hành, cần đọc lại version.";
            if (action.equals("POST /api/assets") || method == PathItem.HttpMethod.DELETE) description = "Chỉ ADMIN. Xóa mềm giữ bản ghi và mã thiết bị; GET thiết bị đã xóa trả 404.";
            if (action.equals("GET /api/assets")) description += " page bắt đầu từ 0; size 1–100; sort: code,name,roomCode,status kèm asc/desc. code tìm không phân biệt hoa thường; status: ACTIVE, REPORTED, MAINTENANCE.";
            if (path.endsWith("/register")) description += " Chỉ tạo USER, không tự cấp ADMIN/TECH. Mật khẩu 8–72 ký tự và tối đa 72 byte UTF-8.";
            if (path.endsWith("/request")) description += " Email có/không có tài khoản nhận cùng thông báo 202. Thư thử xem tại Mailpit cổng 8025; không trả token qua API.";
            if (path.endsWith("/confirm")) description += " Link hạn 15 phút, dùng một lần. Thành công vô hiệu hóa mật khẩu và JWT cũ. Mật khẩu 8–72 ký tự, tối đa 72 byte UTF-8.";
            op.setDescription(description);
            if(path.startsWith("/api/tickets")) op.setDescription("Yêu cầu JWT. Người báo được lấy từ phiên đăng nhập; danh sách chỉ trả phiếu của chính tài khoản. POST yêu cầu assetId, description (1–4000 ký tự), priority NORMAL/HIGH và thiết bị ACTIVE. Tạo phiếu chuyển thiết bị sang REPORTED. GET hỗ trợ page từ 0, size 1–50.");
            var responses = op.getResponses();
            String success = path.endsWith("/register") || action.equals("POST /api/assets") || action.equals("POST /api/tickets") ? "201"
                : path.endsWith("/request") ? "202" : method == PathItem.HttpMethod.DELETE ? "204" : "200";
            if (!success.equals("200")) {
                var response = responses.remove("200");
                if (!responses.containsKey(success)) responses.addApiResponse(success, response == null ? new ApiResponse().description("Thành công") : response);
            }
            if (!publicAuth || path.endsWith("/login")) responses.addApiResponse("401", error("Thiếu/sai/hết hạn JWT, phiên cũ hoặc đăng nhập không hợp lệ"));
            if (!publicAuth) responses.addApiResponse("403", error("Không đủ quyền trên tài nguyên"));
            if (method != PathItem.HttpMethod.DELETE) responses.addApiResponse("400", error("Dữ liệu không hợp lệ; mã đặt lại sai, hết hạn hoặc đã dùng"));
            if (path.contains("{id}")) responses.addApiResponse("404", error("Không tìm thấy thiết bị đang sử dụng"));
            if (path.endsWith("/register") || action.equals("POST /api/assets") || action.equals("PUT /api/assets/{id}"))
                responses.addApiResponse("409", error("Email/mã bị trùng hoặc xung đột phiên bản cập nhật"));
            if (path.endsWith("/request")) responses.addApiResponse("503", error("Chưa gửi được thư đặt lại mật khẩu"));
            if(action.equals("POST /api/tickets")) {
                responses.addApiResponse("404",error("Thiết bị không tồn tại hoặc đã xóa"));
                responses.addApiResponse("409",error("Thiết bị không còn hoạt động, hãy tải lại danh sách"));
            }
            if(path.contains("/attachments")) {
                op.setSummary(method==PathItem.HttpMethod.POST?"Đính kèm ảnh vào phiếu":path.endsWith("/{id}")?"Xem ảnh theo quyền phiếu":"Danh sách ảnh của phiếu");
                op.setDescription("JWT bắt buộc. Người báo, ADMIN hoặc TECH được giao phiếu có quyền. PNG/JPEG tối đa 5 MB, 20 triệu điểm ảnh, 10 ảnh mỗi phiếu. Tệp lưu riêng, không có URL công khai.");
                if(method==PathItem.HttpMethod.POST){var ok=responses.remove("200");responses.addApiResponse("201",ok==null?new ApiResponse().description("Đã lưu ảnh"):ok);responses.addApiResponse("413",error("Ảnh vượt 5 MB"));}
            }
            if(path.equals("/api/tickets/work")) {op.setSummary("Danh sách phiếu xử lý");op.setDescription("ADMIN xem mọi phiếu; TECH chỉ xem phiếu được giao. Phân trang page từ 0, size 1–50.");}
            if(path.equals("/api/tickets/technicians")) {op.setSummary("Danh sách TECH để phân công");op.setDescription("Chỉ ADMIN; trả các kỹ thuật viên còn hoạt động.");}
            if(path.equals("/api/tickets/{ticketId}/parts")) {
                op.setSummary(method == PathItem.HttpMethod.POST ? "Xuất linh kiện cho phiếu sửa" : "Nhật ký thay linh kiện của phiếu");
                op.setDescription("TECH được giao chỉ xuất khi IN_PROGRESS. Body: requestId UUID duy nhất, partId, quantity 1–1000000, note tối đa 1000 ký tự. Đơn giá lấy từ lần nhập gần nhất. Trừ tồn, chứng từ và nhật ký cùng transaction. GET dành cho ADMIN, người báo hoặc TECH được giao.");
                if(method == PathItem.HttpMethod.POST) {responses.remove("200");responses.addApiResponse("201",new ApiResponse().description("Đã xuất kho và ghi nhật ký"));}
                responses.addApiResponse("409",error("Thiếu tồn hoặc phiếu không đang sửa"));
            }
            if(path.endsWith("/events")) {op.setSummary("Lịch sử phiếu theo thứ tự sự kiện");op.setDescription("Người báo, ADMIN hoặc người được giao phiếu có quyền xem.");}
            if(path.endsWith("/assignment")||path.endsWith("/start")||path.endsWith("/restore")) {
                op.setSummary(path.endsWith("/assignment")?"ADMIN phân công phiếu cho TECH":path.endsWith("/start")?"TECH được giao bắt đầu sửa":"TECH ghi kết quả và khôi phục hoạt động");
                op.setDescription("Bắt buộc gửi version hiện tại. Phân công chỉ khi NEW; bắt đầu NEW → IN_PROGRESS; khôi phục IN_PROGRESS → PENDING_CONFIRMATION, cần resolution. Ghi lịch sử cùng giao dịch; giữ nguyên due_at.");
                responses.remove("200");responses.addApiResponse("204",new ApiResponse().description("Đã cập nhật và ghi lịch sử"));
                responses.addApiResponse("409",error("Sai bước xử lý hoặc version cũ"));
            }
        }));
        };
    }
}
