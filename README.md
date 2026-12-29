# CAN Automotive Digital Cluster

Đồ án CE437: cụm đồng hồ số và hệ thống giải trí trên **Raspberry Pi 5**. STM32 gửi trạng thái xe qua CAN để cập nhật đồng hồ, mô hình 3D và cảnh báo trên màn hình cảm ứng 7″.

## Video demo

Chọn ảnh để mở video có âm thanh. Bàn thử dùng mạch thật. Bốn cảnh còn lại ghi màn hình Raspberry Pi ở chế độ Preview.

| [![Bàn thử với keypad, LED và màn hình cảm ứng](docs/demo/bench.jpg)](docs/demo/bench.mp4) | [![Đồng hồ và mô hình xe ở giao diện tối](docs/demo/dashboard.jpg)](docs/demo/dashboard.mp4) |
| :--- | :--- |
| **[01 · Bàn thử CAN ↗](docs/demo/bench.mp4)** · 22 giây<br>Thao tác trên mạch và quan sát phản hồi của màn hình. | **[02 · Cụm đồng hồ ↗](docs/demo/dashboard.mp4)** · 18 giây<br>Xe 3D đổi góc nhìn, báo cửa mở và dây an toàn. |
| [![Bản đồ thu nhỏ phía trên xe ở giao diện sáng](docs/demo/navigation.jpg)](docs/demo/navigation.mp4) | [![Màn hình quay về đồng hồ và hiển thị đuôi xe khi vào số R](docs/demo/interlock.jpg)](docs/demo/interlock.mp4) |
| **[03 · Dẫn đường từ UIT ↗](docs/demo/navigation.mp4)** · 31 giây<br>[Chọn điểm đến (20 giây)](docs/demo/uit.mp4), xem dự báo và theo dõi tuyến trên Dashboard. | **[04 · Từ Theater về số lùi ↗](docs/demo/interlock.mp4)** · 14 giây<br>Video dừng khi vào R. Màn hình chuyển sang góc nhìn phía sau xe. |

## Tính năng

| Nhóm | Thao tác và phản hồi |
|---|---|
| Cụm đồng hồ | Biến trở B10K điều khiển tốc độ. Keypad chọn P/R/N/D và đèn. Xe 3D đổi góc nhìn khi lùi, hiển thị cửa mở và vị trí chưa cài dây an toàn. |
| Đèn và cảnh báo | Xi nhan, hazard, đèn pha, phanh và lùi. Khi chạm hazard, Pi gửi lệnh qua CAN và kiểm tra phản hồi từ STM32. Mất CAN, đồng hồ ẩn tốc độ cũ. |
| Khí hậu | DHT11 đo nhiệt độ và độ ẩm tại bàn thử. HMI cảnh báo khi giá trị vượt ngưỡng. |
| GPS và dẫn đường | Chọn NEO-6M qua UART, iPhone qua Wi-Fi bằng NMEA UDP 4123 hoặc Auto ưu tiên NEO. Chạm chọn đích, nghe hướng dẫn rẽ và xem bản đồ thu nhỏ trên Dashboard. |
| Thời tiết | Xem nhiệt độ và khả năng mưa trong bốn giờ tại điểm đến từ Open-Meteo. |
| Nhạc và radio | Phát Spotify trên Pi, chọn kênh VOV. Mở Dynamic Island để đổi bài, tạm dừng hoặc tua nhạc trong khi vẫn theo dõi tuyến. |
| Điện thoại | Hiện cuộc gọi đến, ưu tiên âm thanh thoại và tạm dừng media. [Thử nghe nói qua ThinkPlus](docs/hardware.md#thử-cuộc-gọi) đôi khi cần chọn lại pi5 trên iPhone. |
| Theater | YouTube, TikTok, trang giới thiệu và trailer của Netflix, Disney+, Prime Video, Apple TV cùng video ngoại tuyến. Khi rời P hoặc mất CAN, HMI dừng video. |
| Cài đặt và chẩn đoán | Giao diện sáng/tối, độ sáng, âm lượng, trạng thái kết nối, tuổi gói CAN, thử tín hiệu trong Preview, phát lại khởi động, về desktop và tắt Pi. |

<details>
<summary><strong>Giao diện trên Raspberry Pi</strong> · 6 ảnh</summary>

| Đồng hồ và xe 3D | Cảnh báo dây an toàn |
|---|---|
| ![Cụm đồng hồ](docs/demo/cluster.png) | ![Cảnh báo theo vị trí ghế](docs/demo/seatbelt.png) |
| **Dự báo tại điểm đến** | **Dẫn đường khi nghe VOV** |
| ![Thời tiết trên tuyến](docs/demo/forecast.png) | ![VOV khi dẫn đường](docs/demo/radio.png) |
| **Điều khiển Spotify** | **Theater khi đỗ xe** |
| ![Spotify trên Dashboard](docs/demo/spotify.png) | ![Danh sách ứng dụng](docs/demo/theater.png) |

Bản đồ dùng MapLibre, OSRM, OpenFreeMap và OpenMapTiles với dữ liệu © [OpenStreetMap contributors](https://www.openstreetmap.org/copyright). Phim đầy đủ phụ thuộc tài khoản, khu vực và DRM của từng dịch vụ.

</details>

## Kiến trúc hệ thống

![Hai node STM32F103C8T6 và Raspberry Pi 5 trao đổi qua CAN 500 kbit/s](docs/architecture.svg)

[Bản vẽ draw.io](docs/architecture.drawio) · [Đấu dây, khung in 3D và ảnh bàn thử](docs/hardware.md) · [Năm bản tin CAN](docs/CAN.md) · [Hướng dẫn chạy](hmi/README.md)

**Phạm vi kiểm thử** · Video ngày 22–23/12 minh họa bản trước đợt sửa V3. Bản V3 cần kiểm tra lại trên phần cứng. Chạy `node tests/verify_v3.cjs` để kiểm tra Spotify bằng dữ liệu giả lập.

<details>
<summary>Nguồn lịch sử phát triển</summary>

Lịch sử tái dựng từ tài liệu, bản sao và video của nhóm. Cả AuthorDate và CommitDate dùng ngày mốc theo UTC+7 với giờ quy ước. Lịch sử được tái dựng ngày 29/12/2026. Xem [HISTORY.md](HISTORY.md) để tra nguồn. Các bước ghép theo mô-đun có thể chưa chạy độc lập và có thể chứa mã hoàn thiện về sau.

Mốc 14–19 trích từ bản sao 01/12. Mốc 34 chứa HMI ChiaSe26. Mốc 44 là ứng viên trial-dot-v3.

[Nguồn mô hình 3D](hmi/models/CREDITS.md) · [Nguồn video ngoại tuyến](hmi/videos/CREDITS.md)

</details>
