# CAN Automotive Digital Cluster

**STM32F103C8T6 · Raspberry Pi 5 · CAN 500 kbit/s · Qt Quick / QML**

Cụm đồng hồ số và hệ thống thông tin, giải trí ô tô trên mô hình hai node. STM32 mô phỏng ECU, Raspberry Pi 5 xử lý dữ liệu xe và hiển thị trên màn hình cảm ứng HDMI 7 inch.

![Dashboard 3D](docs/demo/cluster.png)

## 1. Kiến trúc hệ thống

![Kiến trúc hai node CAN](docs/architecture.svg)

| Node 1 — ECU STM32 | Node 2 — Raspberry Pi 5 |
|---|---|
| STM32F103C8T6, SN65HVD230 | CANable V1.0, SocketCAN `can0` |
| Biến trở B10K, keypad 4×4, DHT11 | Python, PySide6, Qt Quick 3D, QML |
| 10 LED: xi nhan, phanh và lùi | Màn HDMI 7 inch, NEO-6M, loa Bluetooth |

STM32 đọc cảm biến và phím, cập nhật LED, phát khung trạng thái; Pi kiểm tra dữ liệu mới, giải mã và gửi lệnh điều khiển ngược lại. Bản đồ, âm thanh và video xử lý trên Pi, không truyền qua CAN.

[Sơ đồ draw.io](docs/architecture.drawio) · [Đấu dây và khung in 3D](docs/hardware.md) · [Sơ đồ đấu dây draw.io](docs/wiring.drawio)

## 2. Giao thức CAN

| ID | Chiều | DLC | Chu kỳ | Nội dung |
|---|---|---:|---|---|
| `0x180` | STM32 → Pi | 5 | 100 ms | Tốc độ, số, cờ trạng thái, pha khởi động |
| `0x181` | STM32 → Pi | 2 | 2 s | Nhiệt độ, độ ẩm |
| `0x182` | STM32 → Pi | 3 | 100 ms | Dây an toàn, người ngồi ghế phụ |
| `0x200` | Pi → STM32 | 3 | Theo lệnh | Số thứ tự, mã lệnh, giá trị |
| `0x201` | STM32 → Pi | 3 | Theo lệnh | Xác nhận kết quả xử lý |

**Ví dụ khung chính `0x180`:** `36 01 03 09 00` → tốc độ 31,0 km/h, số D, Start và xi nhan trái. Pi kiểm tra độ dài, giá trị và thời hạn dữ liệu. Mất CAN thì ẩn tốc độ cũ và khóa phát video.

[Định nghĩa chi tiết 5 khung CAN](docs/CAN.md)

## 3. Demo hệ thống và tính năng

Bấm Play để xem trực tiếp từng video. Clip 01 ghi bàn thử vật lý; các clip 02–07 minh họa các chức năng với tín hiệu mô phỏng/Preview. Thời lượng, hình ảnh và âm thanh của các video gốc được giữ nguyên.

### 01 — Thao tác trên mô hình thực tế (22 giây)

Hazard, xi nhan phải/trái, số R và vặn biến trở. Mạch STM32, LED và giao diện Pi phản hồi theo thao tác của người dùng.

https://github.com/user-attachments/assets/fde6f434-03be-4591-83b5-e5fcc8b05ef2

### 02 — Demo các chức năng tín hiệu xe (63 giây)

Mô phỏng keypad 4×4 và biến trở để kiểm tra Start, P/R/N/D, đèn, cửa, dây an toàn và tắt máy.

https://github.com/user-attachments/assets/e2ba0c8d-815f-4e49-8ab9-1cd7e8f369e0

### 03 — Cụm đồng hồ và mô hình xe 3D (32,5 giây)

Kim đồng hồ, tốc độ số, nhiệt độ và độ ẩm, đèn pha/cốt, xi nhan, hazard, cảnh báo cửa và dây an toàn. Mô hình 3D đổi góc nhìn theo tình trạng xe.

https://github.com/user-attachments/assets/56e1e1d8-2d8b-4b11-bb43-94887afb9b94

**Ưu tiên góc nhìn:** số lùi → cửa mở → dây an toàn → xi nhan/hazard. Cảnh báo chữ vẫn xuất hiện khi góc nhìn đang ưu tiên tín hiệu khác.

| Cụm đồng hồ | Cảnh báo dây an toàn |
|---|---|
| ![Cụm đồng hồ](docs/demo/cluster.png) | ![Dây an toàn](docs/demo/seatbelt.png) |

### 04 — GPS, dẫn đường và dự báo thời tiết (31,4 giây)

Chọn điểm đến trên MapLibre, định tuyến bằng OSRM, dự báo Open-Meteo tại đích, giọng dẫn đường tiếng Việt và bản đồ thu nhỏ trên Dashboard. Hai nguồn GPS: NEO-6M UART và iPhone NMEA UDP 4123, hoặc Auto.

https://github.com/user-attachments/assets/a48b84ba-8af3-4bf1-953e-21a0dfe135b8

### 05 — Spotify, radio VOV và Dynamic Island (50,1 giây)

Tìm bài hát, phát nhạc trên Pi, quản lý hàng chờ, chuyển bài, tạm dừng và chuyển sang VOV. Dynamic Island cho phép điều khiển media ngay tại Dashboard. Cuộc gọi ưu tiên hơn media; giọng dẫn đường giảm âm lượng nhạc khi đọc.

https://github.com/user-attachments/assets/15d0cd74-de9f-4333-9d5c-8990c0d40759

### 06 — Theater: giải trí khi xe đỗ (62,7 giây)

YouTube, TikTok, trang giới thiệu và trailer Netflix, Apple TV, Disney+, Prime Video cùng thư viện video ngoại tuyến. Chỉ cho phát khi dữ liệu CAN còn hạn, Start hoàn tất, số P, tốc độ 0 và không có cuộc gọi; khi rời P hoặc mất CAN, hệ thống dừng video. Nội dung trực tuyến còn phụ thuộc mạng, tài khoản và DRM.

https://github.com/user-attachments/assets/0a93de7d-3c9c-49c9-b6d6-80c277daecec

### Cuộc gọi Bluetooth

Kết nối iPhone ↔ Pi 5 ↔ loa/mic ThinkPlus qua HFP. Hiện cuộc gọi đến, ưu tiên âm thanh đàm thoại và tạm dừng media. Đã thử nghe nói hai chiều với iPhone thật; đôi khi cần chọn đầu ra pi5 trên iPhone.

| Đang nghe nhạc | Cuộc gọi đến | Đang đàm thoại |
|---|---|---|
| ![Dynamic Island khi nghe nhạc](docs/demo/call-r14-01-music.png) | ![Thông báo cuộc gọi đến với nút nghe và từ chối](docs/demo/call-r14-02-incoming.png) | ![Trạng thái đang đàm thoại](docs/demo/call-r14-03-active.png) |

[Kiểm thử Bluetooth trên bàn thử](docs/hardware.md#thử-cuộc-gọi).

### 07 — Cài đặt hệ thống (40,4 giây)

Đổi giao diện sáng/tối, độ sáng, âm lượng, giọng dẫn đường, nguồn GPS, Wi-Fi, Bluetooth, thiết bị âm thanh, Diagnostics, phát lại màn khởi động, về desktop và tắt Pi có điều kiện.

https://github.com/user-attachments/assets/dd3f5f38-ef83-48e5-a92e-7a7f625e0192

[Toàn bộ 7 tệp MP4 gốc](docs/demo/full/) · [Thử mất CAN và đấu nối thực tế](docs/hardware.md)

## 4. Chạy và kiểm thử

- [Hướng dẫn chạy HMI trên Pi và chế độ Preview](hmi/README.md)
- [Firmware STM32 PB7](firmware/ecu-pb7/) · [Mã thử từng phần](firmware/bench/) · [Phần cứng và STL](hardware/)
- `node tests/verify_v3.cjs`: kiểm thử tự động Spotify bằng dữ liệu giả lập.

Video demo minh họa các bản trước đợt sửa V3. Bản V3 ở repo cần được kiểm tra lại trên phần cứng. Ảnh Preview không phải bằng chứng truyền CAN vật lý.

## 5. Hướng nâng cấp

VietMap, trợ lý giọng nói tiếng Việt, camera lùi thật, mở rộng node CAN cho áp suất lốp, nhiên liệu và cảm biến khoảng cách.

<details>
<summary>Nguồn tài nguyên và lịch sử phát triển</summary>

- Bản đồ: [OpenStreetMap contributors](https://www.openstreetmap.org/copyright), MapLibre, OpenMapTiles, OpenFreeMap, OSRM.
- Thời tiết: Open-Meteo. Các dịch vụ media thuộc nhà cung cấp tương ứng.
- [Ghi công mô hình 3D](hmi/models/CREDITS.md) · [Ghi công video ngoại tuyến](hmi/videos/CREDITS.md).
- [HISTORY.md](HISTORY.md): lịch sử 44 mốc tái dựng từ tài liệu, bản sao và video của nhóm vào ngày 29/12/2026. AuthorDate/CommitDate sử dụng mốc ngày theo UTC+7 với giờ quy ước; một số mốc trung gian chưa chạy độc lập.

</details>
