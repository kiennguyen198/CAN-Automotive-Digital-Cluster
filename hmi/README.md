# HMI giải trí và thông tin CE437

Qt Quick/QML hiển thị giao diện cảm ứng. Backend PySide6 cập nhật dữ liệu, điều khiển nhạc và đọc SocketCAN trên Linux.

Ứng dụng có hai giao diện chính dùng chung CAN, GPS, mô hình 3D và trình phát media. Dùng `--ui 1` để mở Cockpit ban đầu. Mặc định là `--ui 2`, mở Dashboard với đồng hồ tròn, bản đồ thu nhỏ và Theater toàn màn hình. Cả hai hỗ trợ `--windowed --preview` trên laptop. Trong chế độ xem thử, nhấn P để vào số đỗ và D để thử thoát Theater khi xe chuyển số.

Trên Pi, khi đăng nhập, HMI tự mở V2 ở nút nguồn với `--can can0 --standby`. Để thử không có mạch, thoát ứng dụng rồi mở **CE437 HMI V2 (Preview)**. Bản này luôn cách ly với SocketCAN. Trong **Settings → Diagnostics**, vào D để chỉnh tốc độ. Chạm **Return to P** để thoát số lùi và **Reset inputs** để trở về P, tắt các tín hiệu thử và đặt lại cảm biến. Khi dùng CAN, màn hình này hiển thị tuổi gói tin thực và chỉ cho thử đèn pha ở P, tốc độ thô bằng 0. Lệnh thử chỉ được xác nhận khi nhận đúng phản hồi và trạng thái mới từ ECU.

[Tài liệu thiết kế](DESIGN.md) tóm tắt các mẫu UI tham khảo, cách kiểm tra trên bàn thử và hướng phát triển.

## Chạy trên Pi

Mở Terminal trên desktop Raspberry Pi, vào thư mục ứng dụng và chạy `sh launch.sh`. Ứng dụng chạy toàn màn hình và chờ dữ liệu trên `can0`. Dùng `--can <interface>` để chọn một giao diện đã cấu hình. Nhấn Esc để thoát. Dùng `--windowed` để mở dạng cửa sổ.

Khi bật Pi, bản CAN mở ở màn hình chờ. Với gói trạng thái 5 byte, STM32 gửi khóa điện tắt, P, tốc độ gốc bằng 0 và xi nhan, hazard tắt thì chỉ hiện nút nguồn. Chạm nút nguồn sẽ gửi yêu cầu khởi động tới STM32. ECU quyết định chấp nhận và trả trạng thái. Với phiên chưa từng nhận CAN, nút chỉ đánh thức màn hình. Màn hình luôn phân biệt gói tin thực, chưa kết nối và đã mất tín hiệu. Khi đã mất dữ liệu, đưa xe về trạng thái hợp lệ từ ECU để thử lại.

### Media và điều khiển nhanh

- Trong V2, **Music** dùng Spotify trên Pi. **Radio** liệt kê các kênh VOV, chỉ phát sau khi người dùng chọn. Dữ liệu đăng nhập và hồ sơ trình duyệt nằm ngoài gói mã nguồn. QML vẫn hỗ trợ thư viện nhạc cục bộ ở các màn hình dùng trình phát dự phòng.
- **Theater** có sáu lối vào. YouTube và các dịch vụ phim dùng Qt WebEngine. TikTok trên Pi chạy trong Chromium riêng, kèm nút quay về. Mở dịch vụ cần mạng, trạng thái CAN hợp lệ, khóa điện bật, số P và tốc độ gốc bằng 0. Khi mới mở ứng dụng mà chưa nối CAN, có thể xem bố cục Theater, các nút phát vẫn khóa. Chế độ Preview dùng tín hiệu riêng.
- Chạm nút góc trái để về Theater. Với ứng dụng trong Qt, kéo ngắn sang phải hoặc nhấn giữ để mở thanh công cụ. Kéo xa rồi thả để trở về. Chọn **Search** trên YouTube để mở bàn phím cảm ứng và danh sách đã lưu. Khi trang chủ tải chậm, có thể bấm **Search YouTube** ngay trên màn chờ. Nhấn sao trên video để lưu đường dẫn trong hồ sơ hiện tại.
- Trong các dịch vụ phim, **Trailers** mở một danh sách liên kết YouTube riêng. Khi Disney+ hoặc Prime Video trả trang giới hạn khu vực, hoặc khi trang Apple TV trả lỗi kết nối, HMI có thể đề xuất màn này. Chọn **Open site** để xem trang chính thức. Nội dung, đăng nhập, giới hạn vùng, gói thuê bao và DRM do nhà cung cấp quyết định. Ứng dụng không tự điền thông tin, không tạo mã xác thực và không thay nội dung trang đăng nhập.
- Khi cuộc gọi đến, HMI tạm dừng trình phát, thoát video toàn màn hình và ưu tiên thao tác cuộc gọi. TikTok đóng. Khi rời P, xe di chuyển, tắt khóa điện hoặc mất dữ liệu, HMI giải phóng trang video. Về P không tự mở dịch vụ cũ.

### Bản đồ

Trong V2 Preview, ở P và 0 km/h, chọn điểm đến trên bản đồ. Khi tuyến đã hiện, bấm **Forecast** cạnh **End** để xem khả năng mưa tại điểm đến. Chạm hàng trên cùng để thu gọn hoặc mở bảng bốn giờ. Bấm **Forecast** lần nữa để đóng. Khi chuyển số, có cuộc gọi hoặc kết thúc tuyến, màn hình nhường chỗ cho tác vụ chính.

Mỗi lần yêu cầu dự báo chỉ dùng vĩ độ và kinh độ điểm đến đã làm tròn theo bước 0,05° (khoảng 5 km ở TP.HCM). Ứng dụng không gửi đường đi hay điểm xuất phát cho Open-Meteo. Dữ liệu được giữ tối đa 15 phút trong RAM để dùng lại. Mất mạng hoặc lỗi dữ liệu không làm gián đoạn việc chỉ đường. Chế độ CAN và V1 không khởi tạo dịch vụ thời tiết.

Nguồn dự báo là [Open-Meteo](https://open-meteo.com/) theo [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Theo [tài liệu về xác suất mưa](https://open-meteo.com/en/docs), mốc dữ liệu là cuối khoảng một giờ. HMI đổi sang giờ trên Pi, hiển thị khoảng chứa thời điểm đến và tối đa ba giờ kế tiếp. Tỉ lệ không dự báo chính xác phút bắt đầu mưa hay lượng mưa. Địa điểm thử ở Việt Nam, đặt múi giờ Pi tương ứng trước khi thử. [Gói miễn phí](https://open-meteo.com/en/pricing) dành cho mục đích phi thương mại.

Tab **Navigation** dùng bản đồ vector MapLibre và dữ liệu mở khi có WebEngine. Chạm một điểm để tính tuyến ô tô. Chế độ Preview không truyền `--gps` mặc định xuất phát tại UIT. Bản CAN chờ GPS thật. Khi đang đi theo tuyến, Dashboard giữ bản đồ phía trên xe 3D. Chạm **End** để kết thúc tuyến.

Ô **Trạng thái xe** dùng mô hình Porsche 911 GT3 (992) màu trắng với sọc đỏ giữa ca-pô và nóc, số 911 trên cửa và mâm màu đồng trong Qt Quick 3D. Ở P và khi xe đứng yên, kéo một ngón để xoay xe, chụm hoặc tách hai ngón để thu phóng, chạm đúp để đổi nhanh mức zoom. Xi nhan, pha và cốt hiển thị trên mô hình 3D. Nhịp quay mô phỏng của bánh xe tăng theo tốc độ từ 0 đến 300 km/h và đảo chiều ở số R. Khi xe đang chạy hoặc có cảnh báo cửa hay dây đai, camera ưu tiên góc nhìn theo trạng thái xe. [Nguồn và giấy phép mô hình 3D](models/CREDITS.md)

Khi bật khóa điện và vào số R, màn hình hiện cụm đồng hồ, xoay xe ra góc sau và bật đèn lùi trắng. Ra khỏi R, màn hình trở về tab đã chọn. Khi CAN mất dữ liệu trong lúc lùi, đèn lùi tắt và cụm đồng hồ vẫn hiện cảnh báo mất tín hiệu cho tới khi nhận lại trạng thái xe. Xi nhan có tiếng tách theo cả hai pha của nhịp nháy. Cảnh báo cửa phát một tiếng chuông hai nốt khi bắt đầu phát hiện cửa mở lúc xe chạy. Các âm thanh được tạo cho đồ án.

Khi đã nối bộ thu GPS và xác nhận cổng serial, truyền `--gps /dev/ttyUSB0` (thay bằng cổng thực tế). HMI đọc NMEA 9600 baud và báo chờ GPS cho đến khi có tọa độ hợp lệ. Nếu mất GPS 5 giây, HMI giữ tuyến đã tải, ẩn chấm xe và lượt rẽ, đồng thời ngừng đọc chỉ đường. Khi GPS trở lại, HMI khớp vị trí với tuyến cũ. Ở D, ba mẫu liên tiếp lệch tuyến sẽ kích hoạt tính lại. Bật biểu tượng loa trong Navigation để nghe nhắc rẽ tiếng Việt.

Có thể đặt `CE437_MAP_TILE_HOST` và `CE437_MAP_ROUTING_HOST` để dùng máy chủ tương thích khác. URL OSRM cần chứa tiền tố đến trước tọa độ, ví dụ `https://routing.openstreetmap.de/routed-car/route/v1/driving/`.

```sh
python3 -m venv .venv
.venv/bin/python -m pip install -r requirements.txt
sh launch.sh --music "$HOME/Music"
```

## Xem thử trên Windows

Từ thư mục `infotainment`, chạy các lệnh sau bằng PowerShell để mở cửa sổ 800×480 để kiểm tra bố cục. Khi thiếu CAN, các giá trị xe hiện dấu gạch.

```powershell
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe app.py --windowed
```

## Giao thức CAN đề xuất cho breadboard

Dùng CAN cổ điển, ID chuẩn 11 bit. Chọn cùng bitrate ở hai nút (đề xuất 500 kbit/s cho bàn thử). Sau khi cấu hình adapter theo firmware thực tế và xác nhận giao diện SocketCAN, chạy `sh launch.sh --can can0`. Chế độ này dành cho mạng thử STM32–CANable trên bàn.

| ID | Hướng | DLC | Payload theo thứ tự byte |
| -- | -- | -- | -- |
| 0x180 | STM32 → Pi | 4 hoặc 5 | Tốc độ uint16 little-endian × 0,1 km/h, mã số P/R/N/D = 0/1/2/3, cờ trạng thái, pha chào ở byte thứ năm nếu có |
| 0x181 | STM32 → Pi | 2 | Nhiệt độ uint8 0–50 °C, độ ẩm uint8 0–100%. Gửi 255 nếu cảm biến lỗi. Pi ẩn giá trị ngoài khoảng. |
| 0x182 | STM32 → Pi | 3 | Khóa dây ghế lái, tình trạng ghế phụ, khóa dây ghế phụ. Khóa dây dùng 0/1/2 = chưa có dữ liệu/chưa cài/đã cài. Ghế phụ dùng 0/1/2 = chưa có dữ liệu/ghế trống/có người. |
| 0x200 | Pi → STM32 | 3 | Số thứ tự, mã lệnh (1 hazard, 2 đèn pha, 3 khởi động), giá trị 0/1 cho đèn hoặc 1 cho lệnh khởi động |
| 0x201 | STM32 → Pi | 3 | Số thứ tự, mã lệnh, kết quả (0 thành công, khác 0 từ chối) |

Cờ 0x180 theo bit từ thấp đến cao gồm khóa điện, cảnh báo khẩn cấp, đèn pha, xi nhan trái, xi nhan phải, cửa mở và đèn cốt (bit 6). Firmware cũ để bit 6 bằng 0 vẫn hoạt động với sáu trạng thái còn lại. Đề xuất gửi 0x180 mỗi 100 ms và 0x181 mỗi 2 s. Pi ẩn trạng thái xe nếu thiếu 0x180 hợp lệ trong 1 s và ẩn dữ liệu khí hậu sau 6 s. Khi nhận lệnh, STM32 gửi ACK và cập nhật trạng thái đèn trong khung 0x180 kế tiếp. Trong tối đa 1 s, Pi xác nhận thành công khi nhận ACK đúng số thứ tự và mã lệnh, đồng thời thấy trạng thái đèn khớp trên 0x180 sau lúc gửi lệnh.

Các bit xi nhan và hazard biểu thị trạng thái công tắc. HMI tạo nhịp 500 ms sáng và 500 ms tắt cho biểu tượng. Hai mũi tên nằm cùng hàng với tam giác hazard. Khi bật hazard, cả ba biểu tượng chớp cùng pha.

### Kiểm tra trước khi gắn mạch

```sh
python3 scripts/bench_status.py --can can0 --seconds 10
```

Công cụ chỉ đọc bus, không đổi cấu hình và không phát lệnh. Báo cáo tách các ID, độ dài hợp lệ, khoảng trống dài nhất và ACK quan sát được trong thời gian đo. Mã thoát 0 cho biết các kênh đều đủ dữ liệu theo phép đo, 1 khi cần kiểm tra và 2 khi không thể quan sát giao diện. Nếu chưa gắn cảm biến dây an toàn, mục 0x182 sẽ báo thiếu. Phải đối chiếu thêm trạng thái đèn, nút và cảm biến trên mạch thật.

Trong phòng thử phần mềm, chỉ dùng `.venv/bin/python tests/socketcan_bench.py --can vc437qa` với thiết bị ảo `vc437qa` đã tạo sẵn và bật UP. Phép thử này gửi dữ liệu, tự từ chối tên khác hoặc giao diện vật lý. Đóng HMI thử đang sử dụng cùng bus trước khi chạy.

### Nút START trên STM32

Thêm [welcome_start.c](firmware/welcome_start.c) và [welcome_start.h](firmware/welcome_start.h) vào firmware của nhóm. Chọn chân đầu vào theo sơ đồ chân thực tế. Với GPIO kéo lên, nút nối GPIO xuống GND và chuyển mức thấp thành `button_pressed = true` khi gọi hàm cập nhật. Khởi tạo bằng `welcome_start_init` rồi gọi `welcome_start_update` trong vòng lặp bằng `HAL_GetTick()`. Truyền `parked_and_clear = true` khi số P, tốc độ gốc bằng 0 và xi nhan, hazard đều tắt. Mỗi lần nhấn ổn định 30 ms đổi trạng thái khóa điện khi xe đang đỗ.

Đặt bit khóa điện từ `ignition_on` và byte thứ năm của gói `0x180` từ `phase`. Gửi gói ngay khi đổi pha và tiếp tục gửi định kỳ. Pha 5 xoay xe trong 960 ms. Pha 1 và 3 bật hai LED bằng `welcome_start_lamps_on`, lần lượt ở 960–1.200 ms và 1.380–1.620 ms. Pha 2 là khoảng nghỉ giữa hai nhịp. Pha 4 chuyển cảnh sang cụm đồng hồ với đèn tắt, sau đó pha 0 kết thúc màn chào ở 1.960 ms. Gửi pha chào riêng với cờ xi nhan và hazard để Pi hiển thị đúng trạng thái. Pi thoát màn hình chào khi xe rời P, di chuyển, bật xi nhan hoặc hazard, hoặc mất dữ liệu CAN. Gói 4 byte vẫn hiển thị thông tin xe tương thích.

Bit cửa hiện tại biểu thị một đầu vào của mô hình. Hình minh họa dùng cửa trước bên lái. Cảnh báo cửa chuyển đỏ khi tốc độ CAN đạt 1 km/h và trở lại màu hổ phách khi tốc độ xuống dưới 0,5 km/h. Khi chuyển sang nhiều cửa, firmware cần gửi trạng thái riêng của từng cửa.

Gói 0x182 là phần bổ sung tùy chọn cho firmware. Đề xuất gửi mỗi 100 ms khi có tín hiệu từ khóa dây hoặc ghế. HMI nhắc dây khi khóa điện bật hoặc xe di chuyển và cả hai gói 0x180, 0x182 còn hiệu lực. Chỉ nhắc ghế phụ khi biết có người và dây chưa cài. Sau 1 giây thiếu gói 0x182 hợp lệ, trạng thái dây trở về chưa có dữ liệu.

Ngưỡng tiện nghi trên mô hình là nhiệt độ ≤16 °C hoặc ≥35 °C và độ ẩm ≤30% hoặc ≥75% RH. Mỗi cảnh báo cần ba mẫu liên tiếp cùng trạng thái để bật hoặc tắt. Các mẫu được tính cách nhau tối thiểu 1,5 giây. Khi đã cảnh báo, giá trị phải trở lại sâu hơn 2 °C hoặc 5 điểm phần trăm RH vào khoảng bình thường để tránh nhấp nháy quanh ngưỡng. Mất dữ liệu hoặc nhận mã lỗi từ cảm biến sẽ xóa cảnh báo tương ứng và hiển thị dấu gạch.

## Cấu hình Bluetooth ANCS riêng

Địa chỉ Bluetooth không được lưu trong repository công khai. Nếu dùng thông báo cuộc gọi iPhone qua ANCS, lấy đường dẫn thiết bị đã ghép đôi trong BlueZ trên Pi (ví dụ từ `bluetoothctl devices Paired` hoặc `busctl tree org.bluez`), rồi đặt biến môi trường `CE437_ANCS_PHONE_PATH` thành đường dẫn thực tế trước khi chạy `sh launch.sh`. Nếu không đặt biến, helper không chọn điện thoại nào. Không đưa địa chỉ thiết bị, token hoặc cấu hình tài khoản thật vào Git.
