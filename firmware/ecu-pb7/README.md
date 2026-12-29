# Firmware ECU STM32F103C8T6 (C4 = PB7)

Mã nguồn tích hợp được lưu ngày 14/12/2026, dùng cho bàn thử CE437. Bản này độc lập với các bài thử từng phần ở [firmware/bench](../bench/).

## Thành phần

| Tệp | Chức năng |
|---|---|
| `ecu.c` | Vòng lặp ECU, nhận lệnh và truyền 5 khung CAN, đọc DHT11 |
| `board.h` | Cấu hình GPIO, keypad, ADC, bxCAN 500 kbit/s |
| `logic.h` | Máy trạng thái số P/R/N/D, đèn, phanh, cửa, dây an toàn |
| `HMI/firmware/welcome_start.c`, `.h` | Trình tự khởi động và debounce |
| `dht11-read.h` | Đọc và kiểm tra checksum DHT11 |
| `ecu.ld` | Linker script, FLASH 64 KiB, RAM 20 KiB |
| `check.c` | Kiểm thử logic trên máy tính, không cần mạch |

CAN tiêu chuẩn 11 bit: trạng thái xe 0x180, môi trường 0x181, dây an toàn 0x182, lệnh 0x200 và phản hồi 0x201. Xem [sơ đồ đấu dây](../../docs/hardware.md) và [giao thức CAN](../../docs/CAN.md).

## Biên dịch

Dùng GNU Tools for STM32 14.3.rel1 (GCC 14.3.1), chạy tại thư mục này:

```sh
arm-none-eabi-gcc -mcpu=cortex-m3 -mthumb -Os -ffreestanding -nostdlib -T ecu.ld ecu.c HMI/firmware/welcome_start.c -lc -lgcc -o ecu.elf
arm-none-eabi-objcopy -O binary ecu.elf ecu.bin
```

Ngày 29/12/2026 đã biên dịch lại từ đúng các tệp nguồn ở đây. `ecu.bin` thu được 2.388 byte và trùng từng byte với bản lưu `ecu-b7.bin` ngày 14/12/2026.

SHA-256: `deaabe7fea0f9d80b04bb66cb4bcb3f6bd896dde6d395d6bbd9a08748bfc106f`.

## Kiểm thử logic trên máy tính

```sh
gcc -O2 check.c HMI/firmware/welcome_start.c -o check
./check
```

Kết quả: `PASS: power, CAN, indicators, gear and braking, 3001 throttle levels`.

Kiểm thử và đối chiếu bản lưu không thay thế kiểm thử phần cứng. Chưa đọc lại chip ở lần kiểm tra 29/12/2026; không tự nạp lại firmware của bàn thử. Các tệp nguồn ở đây không bị sửa đổi so với bản lưu.
