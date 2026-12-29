# CE437 · Sơ đồ bàn thử

![Nối PB9, PB8, nguồn và bus CAN](wiring.svg)

[Mở bản vẽ draw.io](wiring.drawio) · [Kiến trúc hệ thống](architecture.drawio)

Sơ đồ tín hiệu của bàn thử dùng CANable không cách ly. Hai đầu bus dùng cùng tốc độ 500 kbit/s. Xem [chương trình thử CAN](../firmware/bench/can_test.c) để đối chiếu PB8 và PB9.

## Keypad 4×4

Cột C4 dùng PB7. Các chương trình trong `firmware/bench` là bài thử từng phần, có thể dùng sơ đồ chân cũ. Không nạp chúng như firmware hoàn chỉnh của bàn thử PB7.

[Firmware ECU PB7](../firmware/ecu-pb7/)

![Ma trận phím và các chân STM32](../hardware/keypad-b7-monochrome.svg)

[Mở bản vẽ keypad draw.io](../hardware/keypad-b7.drawio)

## Cụm đèn

![Đấu dây đèn trên bàn thử](../hardware/led-ce437-monochrome.svg)

[Mở bản vẽ cụm LED draw.io](../hardware/led-ce437.drawio)

[Trở về video demo](../README.md)

## Khung màn hình

![Khung in 3D lắp thử với màn HDMI](demo/case.png)

[Ba mẫu STL của nhóm](../hardware/case/) · Màn 7 inch, góc nghiêng 60°, khoang sau 50 mm ở phiên bản sâu.

## Thử mất CAN

![Ảnh chụp trực tiếp màn hình Raspberry Pi 5 khi mất tín hiệu CAN trong Preview](demo/can-lost-pi-preview-20261227.png)

*Ảnh chụp màn hình Pi 5 (800 × 480), mô phỏng mất tín hiệu CAN bằng Preview. Không phải ảnh quay lại màn hình.*

Khi ngắt truyền, kiểm tra dòng CAN lost và dấu gạch thay cho tốc độ. Sau khi khôi phục kết nối, đối chiếu tốc độ với biến trở. Dây nối lỏng tại SN65HVD230 từng làm gián đoạn tín hiệu trên bàn thử.

## Thử cuộc gọi

![Loa ThinkPlus trên bàn thử cùng Pi](demo/call.png)

Khi chọn **pi5** làm đầu ra âm thanh trên iPhone, cả hai bên đều nghe rõ. Việc chuyển đầu ra tự động chưa ổn định.
