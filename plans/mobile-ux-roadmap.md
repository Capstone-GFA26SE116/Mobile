# Kế hoạch nâng cấp UI/UX & Tích hợp Mobile Metanoia

Tài liệu này mô tả chi tiết cấu trúc, các vấn đề hiện tại và đặc tả kỹ thuật cho từng hạng mục chỉnh sửa trên ứng dụng Flutter (`Mobile/`), nhằm tối ưu trải nghiệm cho thiết bị di động (màn hình nhỏ 320–390dp, thao tác một tay), đồng bộ lại chức năng **Focus Time** theo Backend mới, bổ sung **AI Chat**, **Dark Mode**, và nâng cấp hiển thị **Lịch / Dự án**.

---

## 1. Mục tiêu trải nghiệm cần đạt

1. **Mở app là làm việc ngay:** Màn hình **Hôm nay** hiển thị phiên đang chạy hoặc công việc tiếp theo ở vị trí đầu tiên để bắt đầu bằng 1 chạm.
2. **Điều hướng gọn 4 tab + Header chuẩn:** Thanh dưới đáy gồm 4 tab **Hôm nay · Lịch · Công việc · AI Chat**. **Thông báo**, **AI Assistant (giọng nói)** và **Hồ sơ (Profile)** đặt cố định trên Header chung, không dùng `FloatingActionButton` che nội dung.
3. **Focus Time chuẩn xác theo Backend:** Start/Stop đồng bộ trạng thái Task, Subtask, Slot, Milestone; tự khôi phục đúng phiên (kể cả subtask) khi mở lại app; bắt buộc ghi chú khi `Blocked`/`Other`; xử lý phiên tự ngắt (`AUTO_TIMEOUT`).
4. **Lịch trực quan toàn diện:** Cả chế độ Tuần và Tháng đều thấy được toàn bộ công việc, phân biệt rõ **Đã qua / Đang làm / Sắp tới / Trễ** bằng màu sắc, xem đủ thông tin (dự án, milestone, subtask, thao tác nhanh) ngay tại Lịch.
5. **Dự án dễ phân biệt:** Nhìn lướt biết ngay dự án nào đang làm, dự án nào đã kết thúc, tiến độ và khách hàng.
6. **Đồng bộ bố cục & Chế độ Sáng/Tối:** Các màn hình chính dùng chung cấu trúc Header/spacing và hỗ trợ chuyển đổi **Light / Dark / System**.

---

## 2. Bản đồ mã nguồn liên quan

Đường dẫn tính từ thư mục `Mobile/`.

| Hạng mục | File / Thư mục chính | Ghi chú triển khai |
|---|---|---|
| Khởi động & Auth | `lib/main.dart`, `lib/features/auth/screens/auth_gate.dart` | Gắn `ThemeController` vào `MaterialApp` (`theme`, `darkTheme`, `themeMode`). |
| Theme & Màu sắc | `lib/core/theme/app_theme.dart`, `lib/core/constants/app_colors.dart` | Bổ sung `AppTheme.dark`; chuyển các màn hình từ màu tĩnh sang `Theme.of(context).colorScheme`. |
| Điều hướng chính | `lib/features/home/screens/main_shell_screen.dart` | Đổi từ 5 tab sang 4 tab (`Hôm nay`, `Lịch`, `Công việc`, `AI Chat`); giữ `FocusTimerBar`. |
| Hôm nay (Today) | `lib/features/dashboard/screens/dashboard_screen.dart`, `widgets/today_briefing_card.dart` | Đưa việc tiếp theo / phiên đang chạy lên đầu; bỏ FAB Assistant. |
| Trợ lý giọng nói | `lib/features/assistant/screens/assistant_screen.dart`, `logic/assistant_controller.dart` | Giữ nguyên tính năng, chuyển lối vào lên Header chung và nút trong tab AI Chat. |
| Tab AI Chat | `lib/features/copilot/screens/copilot_screen.dart`, `data/copilot_repository.dart` | Đưa thành tab thứ 4; kết nối phân rã task/project và `apply_and_schedule`. |
| Focus Time | `lib/features/focus/logic/focus_session_controller.dart`, `data/focus_repository.dart`, `widgets/focus_stop_bottom_sheet.dart`, `screens/focus_screen.dart` | Cập nhật theo `Backend/docs/FOCUS_START_STOP_REWORK_FE.md` & `FOCUS_SESSION_FE.md`. |
| Nhóm (Group Focus) | `lib/features/groups/screens/groups_screen.dart`, `group_work_screen.dart`, `group_task_screen.dart`, `data/group_repository.dart` | Sửa layout thẻ lời mời; đồng bộ luồng Start/Stop nhóm với cá nhân. |
| Lịch (Schedule) | `lib/features/schedule/screens/schedule_screen.dart`, `models/schedule_models.dart`, `data/schedule_repository.dart` | Hiển thị slot cho cả Tuần/Tháng, màu theo trạng thái/thời gian, gắn tên dự án & chi tiết tại chỗ. |
| Dự án & Nhập liệu | `lib/features/projects/screens/projects_screen.dart`, `create_project_dialog.dart`, `create_task_dialog.dart`, `client_form_dialog.dart`, `milestone_form_dialog.dart` | Phân biệt trạng thái dự án; chuyển các `Dialog` sang `BottomSheet` tối giản. |
| Hồ sơ & Thông báo | `lib/features/profile/screens/profile_screen.dart`, `lib/features/notifications/screens/notifications_screen.dart` | Thêm công tắc Sáng/Tối ở Profile; mở Profile/Notifications từ Header chung. |
| API Endpoints | `lib/core/constants/api_endpoints.dart` | Bổ sung `focusTaskSessions(taskId)` (`/api/focus/task/$taskId/sessions`) và các endpoint còn thiếu. |

---

## 3. Đặc tả chi tiết từng hạng mục chỉnh sửa

### Hạng mục 1: Hệ thống Theme (Sáng / Tối) & Đồng bộ bố cục (Header chung)

1. **Hỗ trợ Light / Dark Mode:**
   * Tạo `ThemeController` (Singleton `ChangeNotifier`, tương tự `FocusSessionController`) lưu lựa chọn `system` / `light` / `dark` vào `StorageService`.
   * Trong `lib/core/theme/app_theme.dart`, bổ sung `static final dark = _buildDarkTheme()` sử dụng `ColorScheme.dark(...)` với độ tương phản rõ cho nền, bề mặt card, viền (`surfaceBorder`), chữ chính/phụ và màu trạng thái.
   * Trong `lib/main.dart`, bọc `MaterialApp` bằng `AnimatedBuilder` lắng nghe `ThemeController` để truyền `theme: AppTheme.light`, `darkTheme: AppTheme.dark`, `themeMode: themeController.themeMode`.
   * Rà soát các màn hình đang dùng trực tiếp `AppColors.background`, `AppColors.surface`, `AppColors.textPrimary`, `AppColors.surfaceBorder`... và thay thế bằng `Theme.of(context).colorScheme` / `Theme.of(context).textTheme` để không bị lỗi chữ đen trên nền tối.
   * Trong `ProfileScreen`, thêm mục **Giao diện (Sáng / Tối / Theo hệ thống)**.

2. **Đồng bộ Header chung cho 4 tab chính:**
   * Tạo widget dùng chung (ví dụ `lib/core/widgets/main_top_header.dart`) với padding ngang chuẩn (`16px`), chiều cao nhất quán.
   * **Bên trái:** Tiêu đề màn hình (hoặc lời chào ở tab Hôm nay).
   * **Bên phải (từ trái qua phải):**
     1. **Nút AI Assistant** (`Icons.record_voice_over` / icon Orb nhỏ): mở `AssistantScreen` (giọng nói).
     2. **Nút Thông báo** (`Icons.notifications_outlined` + badge số chưa đọc từ `NotificationController`): mở `NotificationsScreen`.
     3. **Avatar người dùng**: mở `ProfileScreen`.

---

### Hạng mục 2: Điều hướng 4 Tab & Đưa AI Chat ra ngoài

1. **Cập nhật `MainShellScreen` (`lib/features/home/screens/main_shell_screen.dart`):**
   * Đổi `NavigationBar` thành **4 tab**:
     1. **Hôm nay** (`DashboardScreen`) — Icon `today`.
     2. **Lịch** (`ScheduleScreen`) — Icon `calendar_month`.
     3. **Công việc** (`WorkHubScreen` mới) — Icon `work_outline` / `folder`.
     4. **AI Chat** (`CopilotScreen`) — Icon `auto_awesome` / `chat_bubble_outline`.
   * Giữ thanh `FocusTimerBar` nằm ngay phía trên `NavigationBar`.
   * Bỏ `FloatingActionButton` mở `AssistantScreen` trong `DashboardScreen` (đã chuyển lên Header chung).

2. **Tab Công việc (`WorkHubScreen`):**
   * Gộp `ProjectsScreen` và `GroupsScreen` vào một màn hình vỏ dùng `SegmentedButton` (hoặc 2 tab con) ở ngay dưới Header chung: **Dự án** | **Nhóm** (có thể thêm chế độ xem nhanh *Việc của tôi* nếu cần).
   * Giữ trạng thái từng tab con để khi chuyển qua lại không mất vị trí cuộn/bộ lọc.

3. **Tab AI Chat (`CopilotScreen`):**
   * Cho phép người dùng chat trực tiếp để:
     * Phân rã **Project** thành **Milestones + Tasks** (`/chat/projects/{projectId}/conversations/...`).
     * Phân rã **Task lớn** thành **Subtasks** (`/chat/tasks/{taskId}/...`).
     * Xem bản nháp (`Draft`), chỉnh sửa nhanh và bấm **Áp dụng & Tạo lịch** (`/apply` hoặc `/apply-and-schedule`).
   * Đặt nút chuyển nhanh sang **AI Assistant (Giọng nói)** ngay trên Header của tab này.

---

### Hạng mục 3: Tích hợp lại Focus Time chuẩn theo Backend Rework

> **Tài liệu gốc bắt buộc đối chiếu:** `Backend/docs/FOCUS_START_STOP_REWORK_FE.md` và `Backend/docs/FOCUS_SESSION_FE.md`.

1. **Bổ sung API Endpoint (`api_endpoints.dart` & `focus_repository.dart`):**
   * Thêm `static String focusTaskSessions(String taskId) => '/api/focus/task/$taskId/sessions';`.
   * Thêm hàm `getTaskSessions(String taskId)` vào `FocusRepository`.

2. **Luồng Start (`POST /api/focus/start`):**
   * Gửi đúng body theo ngữ cảnh:
     * Task không lịch: `{ "taskId": ... }`
     * Slot của task: `{ "taskId": ..., "scheduleSlotId": ... }`
     * Subtask không lịch: `{ "taskId": ..., "subTaskId": ... }`
     * Slot của subtask: `{ "taskId": ..., "subTaskId": ..., "scheduleSlotId": ... }`
   * **Xử lý `409 FOCUS_SESSION_CONFLICT`:** Không hiển thị lỗi đỏ; đọc `details` từ response và chuyển người dùng sang phiên đang chạy.
   * **Xử lý `warning == "STARTED_VERY_EARLY"`:** Phiên đã được tạo; hiện dialog hỏi *"Bạn bắt đầu sớm X phút so với lịch, đúng không?"* — nếu chọn **Không**, gọi `stopSession` ngay lập tức.
   * **Khóa nút Start khi đã xong:** Với Task hoặc Subtask có trạng thái `Done` hoặc `Skipped`, ẩn hoặc vô hiệu hóa nút Start (vì Backend trả `400`).

3. **Khôi phục phiên & Đồng hồ (`FocusSessionController`):**
   * Đồng hồ hiển thị tính dựa trên `elapsedSeconds` và `serverTime` từ Backend (không tự suy diễn theo giờ máy cục bộ khi mới tải).
   * Vì `GET /api/focus/current` **không trả về `subTaskId`**, ngay sau khi `/current` trả về một phiên đang chạy với `taskId`, gọi `GET /api/focus/task/{taskId}/sessions` và tìm item có `state == "Running"` để lấy chính xác `subTaskId` (thay thế việc chỉ dựa vào cache `StorageService`).

4. **Luồng Stop (`POST /api/focus/{sessionId}/stop` & `FocusStopBottomSheet`):**
   * Không gửi `subTaskId` trong body Stop.
   * **Validate bắt buộc `note`:** Khi người dùng chọn `Blocked` hoặc `Other`, **bắt buộc nhập ghi chú** (vô hiệu hóa nút Stop hoặc báo lỗi inline ngay ở FE nếu `note` trống, đồng thời vẫn bắt mã lỗi `400` từ server và giữ nguyên form đang mở).
   * **Xử lý `409` khi bấm Stop đúp:** Coi như phiên đã dừng thành công, đóng sheet và gọi `refreshCurrentSession()`.
   * **Xử lý hoàn thành Task không có Subtask:** Nếu Stop với lý do `Completed` trên task không có subtask, slot chuyển `Done` nhưng task vẫn `InProgress`. Hiển thị hộp thoại hỏi nhanh: *"Đánh dấu công việc này là hoàn thành?"* — nếu đồng ý thì gọi `PUT /api/tasks/{id}` chuyển `Done`.

5. **Tải lại dữ liệu sau Start / Stop:**
   * Sau Start hoặc Stop thành công, phát sự kiện/callback để các màn hình (`DashboardScreen`, `ScheduleScreen`, `ProjectDetailScreen`) **tải lại** dữ liệu (`task`, `subtasks`, `schedule-slots`, `milestone`), tuyệt đối không tự tính trạng thái ở FE.

6. **Xử lý phiên tự ngắt (`AUTO_TIMEOUT`) & Việc nhóm:**
   * Khi `getPendingConfirmations()` có dữ liệu (`PendingConfirmation`), hiển thị dialog yêu cầu người dùng xác nhận thời gian thực tế, sửa số phút, hoặc hủy bỏ (`POST /api/focus/{sessionId}/confirm`).
   * Kiểm tra và thống nhất luồng Start/Stop của việc nhóm (`GroupFocusController.cs` phía Backend với `group_work_screen.dart` / `group_task_screen.dart` phía Mobile).

---

### Hạng mục 4: Tối ưu nhập liệu cho Mobile (Bottom Sheet tối giản)

* **Giữ nhập liệu thủ công nhưng gọn nhẹ hơn:** Không loại bỏ hoàn toàn vì người dùng vẫn cần tạo/sửa nhanh 1 công việc mà không cần mở AI Chat.
* **Chuyển toàn bộ `showDialog` sang `showModalBottomSheet`:**
  * Áp dụng cho: `create_project_dialog.dart`, `create_task_dialog.dart`, `client_form_dialog.dart`, `milestone_form_dialog.dart`.
  * Dùng `isScrollControlled: true`, bọc nội dung trong `SafeArea` + `Padding(bottom: MediaQuery.of(context).viewInsets.bottom)` để bàn phím ảo không che nút **Lưu**.
* **Tối giản số trường hiển thị ban đầu:**
  * Chỉ hiện 2–3 trường chính (Tên, Dự án/Milestone, Thời lượng/Deadline).
  * Các trường phụ (mô tả chi tiết, độ ưu tiên nâng cao, ghi chú...) đặt trong `ExpansionTile("Tùy chọn thêm")` mặc định đóng.

---

### Hạng mục 5: Nâng cấp Tab Lịch (`ScheduleScreen`)

1. **Hiển thị đầy đủ công việc ở cả Tuần và Tháng:**
   * Ở cả chế độ **Tuần** và **Tháng**, mỗi ô ngày hiển thị các dấu màu (dots/bars) theo trạng thái các slot trong ngày đó.
   * **Bên dưới lưới lịch luôn hiển thị danh sách công việc của ngày đang chọn**, đảm bảo không bị sót việc khi xem theo tháng hoặc tuần.
   * Kiểm tra `ScheduleRepository.getCalendarRange` để đảm bảo tải đủ cả slot cá nhân, slot nhóm, deadline và sự kiện Google Calendar.

2. **Quy ước màu sắc Đã qua / Đang làm / Sắp tới / Trễ:**
   * **Hoàn thành (`Done`):** Màu xanh lá dịu / xám nhạt, kèm icon check.
   * **Quá hạn / Bỏ lỡ / Lố giờ (`Missed`, `Overrun`, hoặc đã qua `endTime` mà chưa `Done`):** Màu đỏ / cam cảnh báo.
   * **Đang chạy (`InProgress`):** Màu nhấn chính (`primary`) + viền nổi bật + badge `Đang chạy`.
   * **Sắp tới (`Approved`, `Due` với `startTime > now`):** Màu xanh dương / tím rõ nét.
   * **Tạm hoãn / Đề xuất (`Postponed`, `Proposed`):** Màu vàng hổ phách / viền nét đứt.

3. **Hiển thị đầy đủ thông tin công việc ngay tại Lịch:**
   * Trên thẻ slot trong danh sách ngày: hiển thị **Tên công việc**, **Tên dự án** (badge màu riêng của dự án), **Khung giờ**, **Thời lượng**, **Trạng thái**.
   * Khi chạm vào slot -> mở **Bottom Sheet chi tiết công việc**: hiển thị đầy đủ **Tên dự án**, **Milestone**, **Subtask** (nếu có), **Mô tả**, **Thời gian dự kiến vs thực tế**, kèm các nút hành động trực tiếp (**Bắt đầu Focus**, **Xin thêm giờ** qua `OverrunSheet`, **Dời lịch**), không bắt người dùng quay lại tab Projects để tìm kiếm.
   * *(Lưu ý kỹ thuật: Kiểm tra `CalendarSlotModel` và API `/api/calendar` xem đã có `projectName`/`projectId`/`milestoneTitle` chưa; nếu API chưa trả đủ thì map từ cache danh sách dự án hoặc đề xuất Backend bổ sung vào DTO).*

---

### Hạng mục 6: Nâng cấp Tab Dự án (`ProjectsScreen`) & Hôm nay (`DashboardScreen`)

1. **Tab Hôm nay (`DashboardScreen`):**
   * Sắp xếp lại thứ tự từ trên xuống:
     1. **Header chung** (Lời chào + AI Assistant + Thông báo + Profile).
     2. **Thẻ Phiên đang chạy / Việc tiếp theo (Up Next)** — nút **Bắt đầu / Xem phiên** nổi bật 1 chạm.
     3. **Dải ngày trong tuần & Lịch trình hôm nay** (`TodayScheduleSection`).
     4. **AI Focus Today** (`TodayBriefingCard`).
     5. **Thống kê nhịp làm việc** (`PersonalWorkInsights` & `ProductivityInsightBanner` — thu gọn lại).

2. **Tab Dự án (`ProjectsScreen`):**
   * Thu gọn 4 KPI Cards hiện tại thành **1 hàng tóm tắt nhỏ gọn** (hoặc thanh chip số liệu) để danh sách dự án hiện lên ngay nửa trên màn hình.
   * **Thẻ dự án dễ phân biệt:**
     * Thanh màu định danh dọc bên cạnh trái thẻ.
     * Hiển thị rõ: **Tên dự án**, **Tên khách hàng (Client)**, **Badge trạng thái**, **Deadline** (số ngày còn lại / quá hạn), và **Thanh tiến độ `%` hoàn thành**.
     * **Tách biệt Đang làm vs Đã kết thúc:** Nhóm `Active` / `InProgress` hiển thị nổi bật ở trên; nhóm `Completed` / `Done` tách thành mục riêng bên dưới (có thể thu gọn) với nền dịu màu hơn và badge `Hoàn thành`.

3. **Tab Nhóm (`GroupsScreen`):**
   * Sửa layout thẻ lời mời (`Invitations`): đặt tên nhóm + vai trò ở hàng trên, 2 nút `Decline` / `Join` ở hàng dưới (căn phải) để không bị ép dòng chữ trên màn hình 320–360dp.

---

## 4. Lộ trình triển khai theo 4 đợt

| Đợt | Phạm vi công việc | Tiêu chí nghiệm thu (Definition of Done) |
|---|---|---|
| **Đợt 1 · Theme, Header & 4 Tab** | `AppTheme.dark`, `ThemeController`, công tắc Sáng/Tối ở Profile; `MainTopHeader` chung (AI Voice, Chuông, Avatar); `MainShellScreen` 4 tab (Hôm nay, Lịch, Công việc, AI Chat); bỏ FAB Assistant. | Đổi Sáng/Tối mượt trên toàn bộ màn chính, không lỗi tương phản chữ; chuyển 4 tab giữ trạng thái; mở được AI Assistant và AI Chat gọn gàng. |
| **Đợt 2 · Focus Time Rework** | Cập nhật `FocusRepository`, `FocusSessionController`, `FocusStopBottomSheet`, `FocusScreen` và đồng bộ Group Focus theo `FOCUS_START_STOP_REWORK_FE.md`. | Start/Stop cập nhật đúng Task/Subtask/Slot; mở lại app khôi phục đúng cả `subTaskId`; `Blocked`/`Other` bắt buộc nhập `note`; xử lý `409`, `STARTED_VERY_EARLY`, `AUTO_TIMEOUT`. |
| **Đợt 3 · Lịch, Dự án & Hôm nay** | Đưa việc tiếp theo lên đầu `DashboardScreen`; nâng cấp `ScheduleScreen` (màu theo trạng thái/thời gian, hiện Project/Milestone/Chi tiết tại chỗ ở Tuần & Tháng); nâng cấp thẻ `ProjectsScreen` & `GroupsScreen`. | Nhìn Lịch phân biệt được việc đã qua/sắp tới/trễ và biết ngay thuộc Dự án nào; nhìn tab Dự án phân biệt rõ đang làm vs đã xong. |
| **Đợt 4 · Tối ưu nhập liệu** | Chuyển 4 dialog tạo/sửa sang `ModalBottomSheet` tối giản với `ExpansionTile` tùy chọn thêm. | Mở bàn phím ảo không che nút Lưu; tạo nhanh Project/Task/Client/Milestone thoải mái bằng một tay trên màn 320dp. |

---

## 5. Kiểm tra & Tối ưu sau mỗi đợt

* **Kiểm tra tĩnh & Unit/Widget Test:** Chạy `flutter analyze` và `flutter test` trong thư mục `Mobile/`. Bổ sung test vào `test/features/<tính_năng>/` cho các luồng mới (đặc biệt là `FocusSessionController`, validate `FocusStopBottomSheet`, mapping màu trạng thái `ScheduleScreen`, và `ThemeController`).
* **Kiểm tra thiết bị thật / màn hình nhỏ:** Test ở chiều rộng `320dp` và khi tăng cỡ chữ hệ thống (`textScaleFactor` lớn), kiểm tra ở cả **Light Mode** và **Dark Mode**, kiểm tra khi bàn phím ảo mở.
* **Hiệu năng:** Tránh tải toàn bộ dữ liệu các tab cùng lúc khi mới mở app; ưu tiên tải tab **Hôm nay** và `GET /api/focus/current` trước, các tab khác tải lười (lazy load) khi người dùng mở lần đầu.
