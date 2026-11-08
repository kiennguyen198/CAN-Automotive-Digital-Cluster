# CAN bàn thử

STM32 → SN65HVD230 → CAN bus → CANable → SocketCAN → HMI

Khung chuẩn 11 bit, 500 kbit/s. STM32 phát trạng thái xe (0x180), khí hậu (0x181) và dây an toàn (0x182). HMI gửi lệnh (0x200) và theo dõi phản hồi (0x201). Khi thử mất kết nối, kiểm tra cả trạng thái cảnh báo lẫn phục hồi sau khung hợp lệ.
