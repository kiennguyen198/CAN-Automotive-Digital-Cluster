# Thiết kế HMI CE437

## Tham khảo

| Nguồn | Quan sát | Áp dụng cho màn 7 inch |
| --- | --- | --- |
| [Volvo XC40](https://www.volvocars.com/static/support-content/pdfs/uk_en-GB_xc40-recharge-pure-electric_2024_UM_76c3514869d56806ea61e9b6926308fc.pdf) và [Polestar 2](https://www.polestar.com/uk/manual/polestar-2/2024/article/647f94d3f91d691fc0a8015136404d8d?hl=en-GB) | Cụm đồng hồ ưu tiên tốc độ và đèn báo. Khi dẫn đường có thể hiện bản đồ hoặc hướng rẽ tùy chế độ. | Để tốc độ và P/R/N/D ở vị trí cố định. Hiện tóm tắt tuyến thật khi đã chọn tuyến. |
| [Tesla Model 3](https://www.tesla.com/ownersmanual/model3/en_uy/GUID-01F1A582-99D1-4933-B5FB-B2F0203FFE6F.html) và [Android for Cars](https://developers.google.com/cars/design/create-apps/apps-for-drivers/templates/navigation-template) | Bản đồ là phần chính trong màn dẫn đường. Tóm tắt chuyến đi và các nút bản đồ chiếm ít diện tích. | Giữ bản đồ lớn, một lần chạm để tính tuyến ô tô. Có nút về vị trí và nút xóa tuyến. |
| [Android Automotive Media](https://developers.google.com/cars/design/automotive-os/apps/media/interaction-model/playing-media) | Màn phát nhạc có điều khiển phát, tạm dừng, chuyển bài và danh sách nội dung. | Đặt điều khiển phát và tiến độ bên trái, danh sách tệp nhạc bên phải. |
| [Qt Neptune 3](https://github.com/qtproject/qt-apps-neptune3-ui) và [QT-IVI](https://github.com/abdelrahmankhaled14/QT-IVI) | Các ví dụ Qt tách ứng dụng theo chức năng như điều hướng, media và cài đặt. | Đồng nhất điều khiển, bảng màu và thanh tab. Chỉ tạo bản đồ khi mở tab Chỉ đường. |
| [Automotive IVI Cluster](https://github.com/Cohort15-cmd/automotive-ivi-cluster) và [IVI Simulator](https://github.com/Cohort15-cmd/automotive-ivi-simulator) | Cụm đồng hồ QML, mô phỏng ECU và thu/phát lại tín hiệu là những phần riêng. | Đọc trạng thái xe từ SocketCAN. Chỉ hiển thị dữ liệu đủ mới và báo khi ECU không phản hồi. |

## Kiểm tra trên bàn thử

- Mặc định ứng dụng chờ dữ liệu trên SocketCAN. Khi chưa nhận đủ dữ liệu, tốc độ, số và cảm biến tương ứng hiển thị dấu gạch.
- STM32 gửi tốc độ, số và trạng thái xe. Kiểm tra đèn báo và cảnh báo cửa trên màn hình. Ngừng gửi CAN để xác nhận giá trị hết hạn được ẩn.
- Khi thử nút đèn trên giao diện, đối chiếu phản hồi ECU với LED thật. ACK xác nhận lệnh, còn trạng thái đèn trên giao diện đến từ gói trạng thái ECU.
- Thử GPS ngoài trời khi đã nối bộ thu. Khi có vị trí và Internet, chạm vào bản đồ để xem tuyến ô tô và tóm tắt trên cụm đồng hồ.

## Hướng hoàn thiện

1. Ghép STM32, CANable và Pi, rồi kiểm tra tính toàn vẹn của trạng thái khi ECU mất kết nối hoặc khởi động lại.
2. Đọc tọa độ GPS thật, đối chiếu vị trí với tuyến để hiện hướng rẽ kế tiếp và tính lại khi xe đi lệch.
3. Chỉ bật cảnh báo giới hạn đường khi có nguồn dữ liệu giới hạn và xác định đúng đoạn đường đang đi.

## Mô hình xe 3D

`VehicleScene.qml` dựng mô hình ngay trong ứng dụng Qt Quick 3D. Camera dùng cùng tiến trình cho góc quay, góc nghiêng, điểm ngắm và khoảng cách. Khi chuyển vào cabin, camera nâng góc trước rồi mới tiến sát ghế. Nóc mờ dần theo chuyển động và dấu ghế bật sau khi nội thất đã lộ. Cửa lái xoay 38° theo cờ CAN. Nếu CAN bị gián đoạn, mô hình giữ tư thế cuối và giảm độ sáng. [Nguồn và thay đổi đối với mô hình](models/CREDITS.md)

Hai ô cảm biến đặt số đo trên một thang có dải tiện nghi lấy từ cùng ngưỡng của bộ cảnh báo. Dấu vị trí di chuyển giữa hai số đo hợp lệ. Khi mức cảnh báo thay đổi sang cao hoặc thấp, ô tương ứng nhấn sáng một lần và giữ nhãn trạng thái. Khi mất mẫu, ô ẩn dấu vị trí và hiện dấu gạch.

Viền và mặt số đồng hồ được tô thành các lớp riêng để giữ tương phản với số tốc độ. Hình xe dùng ánh sáng môi trường HDRI và đèn viền, còn nền phía sau dùng các chuyển sắc tĩnh. Trên Pi 5, ứng dụng yêu cầu OpenGL ES 3.1 để Qt có thể lọc ảnh ánh sáng lúc khởi động. [Nguồn ảnh ánh sáng](models/CREDITS.md)

## Hình minh họa từ bản trước

`VehicleSilhouette.png` là ảnh PNG nền trong suốt do ImageGen tạo để minh họa cụm trạng thái xe.

<details>
<summary>Prompt tạo ảnh</summary>

> Create one isolated premium digital automotive dashboard asset. A realistic CGI product render of an original unbranded compact electric sports sedan in metallic icy silver with a black panoramic glass roof, seen from a slightly front-biased elevated three-quarter angle showing front and left side, front pointing slightly toward lower left. Fully visible car centered in a wide landscape frame with tight padding on every side. Precision automotive surfacing, broad cool silver highlights and subdued soft reflections, refined OEM-like lighting. All lamps off, no chrome badges, no readable plate, no logos, no text, no scene, no floor plane, no speed marks or UI, true transparent background. Readable at 280 px wide and intended to be composited over a deep dark blue instrument display. 3:2 or wide asset.

</details>

`VehicleDoorOpen.png` là phiên bản cửa trước mở do ImageGen chỉnh từ cùng ảnh gốc. Hai hình có cùng khung và góc nhìn để chuyển trạng thái trong 230 ms. QML dùng hình sơ đồ hai ghế để chỉ vị trí cần cài dây.

<details>
<summary>Prompt chỉnh ảnh cửa mở</summary>

> Edit the provided transparent 1536×1024 production image of the silver sedan to create its door-open state for the same automotive HMI. Preserve the identical car model, exact camera, canvas size, zoom, wheel and bumper and roof coordinates, lighting and alpha. Modify only the visible driver's front door on the viewer's right side. Hinge that door outward about 20–25 degrees at its front A-pillar, show a clear dark opening and a glimpse of the interior, and keep the open door fully inside the canvas. Keep the rear door shut and both wheels fixed. The door opening must read instantly when scaled to 210 pixels wide. Keep the transparent background, no text, no arrows, no glows, no additional objects, no perspective change or crop. The result will crossfade with the original, so keep every unchanged area as close to pixel-identical as possible.

</details>
