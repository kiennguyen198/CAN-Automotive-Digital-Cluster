# CE437 · Automotive HMI

Raspberry Pi 5 • Qt/QML • SocketCAN • STM32F103

Lịch sử tái dựng từ tài liệu, bản sao và video của nhóm. Cả AuthorDate và CommitDate dùng ngày mốc theo UTC+7 với giờ quy ước. Lịch sử được tái dựng ngày 29/12/2026. Xem HISTORY.md để tra nguồn. Các bước ghép theo mô-đun có thể chưa chạy độc lập và có thể chứa mã hoàn thiện về sau.

## Bàn thử

- Raspberry Pi 5 và màn cảm ứng HDMI 7 inch, USB touch, 800×480.
- CANable phía Pi, STM32F103 và SN65HVD230 phía vi điều khiển.
- Keypad 4×4, 10 LED, biến trở B10K, DHT11.
- GPS NEO hoặc iPhone, âm thanh Bluetooth ThinkPlus K3 Pro.

Các chương trình trong firmware/bench là bài thử từng phần. Không dùng chúng làm firmware cuối cho sơ đồ PB7.

## Bản CAN trước trợ lý giọng nói

Mốc 14–19 trích tệp từ bản sao 01/12. Mốc 20–34 ghép theo chức năng đến bản HMI ChiaSe26 đầy đủ. Mốc 44 là ứng viên trial-dot-v3. Xem [hướng dẫn HMI](hmi/README.md). Chạy `node tests/verify_v3.cjs` để thử Spotify bằng dữ liệu giả lập. Cần kiểm tra phần cứng riêng.
