# Notch

Ứng dụng Dynamic Island dành cho macOS, được xây dựng bằng **SwiftUI + AppKit**. Rê chuột vào vùng island ở giữa mép trên màn hình để mở bảng điều khiển; bảng tự thu gọn khi rời chuột.

Notch có **điều khiển nhạc thật, khay file tạm, tiếp nhận ảnh chụp màn hình và trạng thái sạc**. Ứng dụng chạy trên thanh menu, không xuất hiện trong Dock.

Phiên bản hiện tại: **Notch 0.9.1** · Tiện ích Chrome: **Notch · YouTube Skip Ad 0.2.1**.

## Tính năng

- **Island mở/thu gọn:** giao diện nhỏ gọn, chuyển động bám sát mép trên màn hình và chừa khoảng trống cho camera. Chiều cao thu gọn khớp với vùng tai thỏ thực tế, không nhô thêm xuống nội dung bên dưới.
- **Nhạc đang phát:** lấy dữ liệu Now Playing của macOS từ Music, Spotify và nội dung phát trong trình duyệt, bao gồm YouTube.
- **Điều khiển nhạc:** Play/Pause đặt chính giữa, chuyển bài và tua khi trình phát hỗ trợ. Bấm hoặc kéo nút trên thanh thời lượng để chọn thời điểm; lệnh tua được gửi khi thả chuột. Khi thanh nhận bàn phím, phím mũi tên tua 5 giây, giữ Shift để tua 15 giây. Âm lượng được điều chỉnh bằng bàn phím Mac.
- **Màu theo bài hát:** cụm vạch nhạc ở chế độ thu gọn và thanh thời lượng lấy màu chủ đạo từ ảnh bìa. Màu quá tối được làm sáng để dễ nhìn; không có ảnh thì dùng màu trung tính. Giao diện bỏ hai nút ghim/thu gọn và dòng thông tin cố định ở đáy.
- **Ảnh bìa thật:** dùng ảnh do trình phát cung cấp qua macOS. Với YouTube, đây thường là ảnh thu nhỏ của video nếu trình duyệt công bố ảnh đó. Khi không có ảnh, Notch hiển thị biểu tượng nốt nhạc.
- **Chuyển bài nhanh:** nút trước/sau nhận ngay lần bấm đầu khi Notch chưa có tiêu điểm. Lệnh được gửi trực tiếp tới MediaRemote, không phải mở tiến trình mới cho mỗi lần bấm; nút sẵn sàng lại sau khi gửi lệnh. Dữ liệu được đọc theo khối, ảnh bìa và màu được xử lý ở nền để tiêu đề và thời lượng cập nhật trước. Khi trình phát tạm xóa dữ liệu lúc chuyển bài, thông tin cũ được giữ tối đa 3 giây để tránh chớp bảng trống; bài mới hiển thị ngay khi có dữ liệu. Thời gian tải bài mới vẫn phụ thuộc trình phát và mạng.
- **Khay file tạm:** kéo file hoặc thư mục vào island, sau đó kéo sang ứng dụng khác, mở hoặc tìm trong Finder.
- **Ảnh chụp màn hình:** ảnh mới xuất hiện trong khay tạm; sau 10 giây, ảnh chưa được sử dụng mới chuyển ra Màn hình nền.
- **Trạng thái sạc:** chỉ hiển thị khi cắm nguồn, phân biệt đang sạc với đã cắm nhưng tạm dừng sạc.
- **Tự khởi động khi đăng nhập:** sử dụng cơ chế đăng ký ứng dụng của macOS.
- **YouTube Skip Ad:** tiện ích Chrome đi kèm cho phép bấm bỏ qua quảng cáo từ Notch khi YouTube đã hiện nút bỏ qua.

## Yêu cầu

- **macOS 14 trở lên**.
- **Swift 6.0 trở lên**, thông qua Xcode hoặc Apple Command Line Tools, để biên dịch từ mã nguồn.
- **Node.js 22 trở lên** nếu chạy bộ kiểm thử tiện ích Chrome.
- Google Chrome nếu sử dụng YouTube Skip Ad.

Bộ chuyển đổi MediaRemote được lưu sẵn dưới dạng mã nguồn và biên dịch bằng clang của Apple. Không cần Homebrew, CMake, máy chủ, tài khoản riêng hay API key để chạy Notch.

## Biên dịch và chạy

```bash
git clone https://github.com/TigerKhuat/Dynamic-Island.git
cd Dynamic-Island
bash scripts/run.sh
```

Script sẽ biên dịch ứng dụng và bộ chuyển đổi nhạc, đóng gói, ký cục bộ rồi mở `dist/Notch.app`. Có thể mở `Package.swift` bằng Xcode để chỉnh sửa mã nguồn. Khi thử tính năng nhạc, hãy chạy bản `.app` đã đóng gói vì bản này chứa đầy đủ framework và tài nguyên đi kèm.

Để tạo bản tối ưu:

```bash
bash scripts/build.sh release
open dist/Notch.app
```

Thoát bản Notch đang chạy trước khi thay thế hoặc mở bản vừa biên dịch. Chữ ký ad-hoc phục vụ phát triển cục bộ; phân phối sang máy Mac khác cần xử lý ký Developer ID và công chứng ứng dụng với Apple.

### Cài vào Applications

Sau khi biên dịch, chuyển `dist/Notch.app` vào `/Applications`, rồi mở bản trong thư mục đó. Toàn bộ biểu tượng, framework và chương trình phụ trợ nằm trong gói ứng dụng.

### Tự mở cùng máy Mac

Trong menu **Notch**, bật **Launch at login**. Tùy chọn này cũng có trong menu biểu tượng Notch trên thanh menu. Nếu macOS yêu cầu duyệt, chọn **Approve in Login Items…**.

Ứng dụng sử dụng `SMAppService.mainApp`, không tạo LaunchAgent riêng. Notch cần được đặt trong `/Applications` hoặc thư mục `Applications` của người dùng. Ứng dụng tự mở sau khi đăng nhập; không chạy trước màn hình đăng nhập. Có thể tắt tùy chọn trong Notch hoặc Cài đặt hệ thống → Cài đặt chung → Mục đăng nhập.

## Sử dụng island

| Thao tác | Kết quả |
| --- | --- |
| Rê chuột vào island | Mở bảng điều khiển; rời chuột sẽ thu gọn sau một khoảng trễ ngắn. |
| Bấm tiêu đề | Mở island; bảng vẫn tự thu khi rời chuột. |
| Nhấn Escape khi bảng đang nhận bàn phím | Thu gọn island; cũng có thể dùng **Collapse island** trong menu. |
| Chọn **Music** | Hiển thị nhạc, ảnh bìa và các nút điều khiển của trình phát hiện tại. |
| Chọn **Files** | Mở khay file tạm; bấm dấu **+** hoặc vùng khay trống để chọn file. |
| Kéo file vào island đang thu gọn | Tự mở khay và thêm file. |

Bảng mở có diện tích khoảng một nửa thiết kế ban đầu, khoảng **400 × 186 point** trên màn hình không có notch. Vị trí ban đầu ưu tiên màn hình có notch, hoặc màn hình chính nếu không có notch. Khi cấu hình màn hình thay đổi, vị trí được tính lại. Hiệu ứng chuyển động tuân theo tùy chọn **Giảm chuyển động** của macOS.

### Nhạc và trạng thái sạc

Tên bài, nghệ sĩ/kênh, ứng dụng nguồn, trạng thái phát/tạm dừng và thời lượng lấy từ phiên Now Playing đang hoạt động. Không có phiên phát thì hiển thị **Nothing playing**, không dùng bài hát giả. Notch giữ nguyên trạng thái tạm dừng cho đến khi có thao tác phát.

Các nút chuyển bài và tua chỉ hoạt động khi trình phát hỗ trợ. Nội dung trực tiếp hoặc không có thời lượng không có khả năng tua. Ảnh bìa của tính năng nhạc đến từ macOS; Notch không đoán URL để tải ảnh thu nhỏ.

Khi cắm nguồn, tia sét xanh biểu thị **đang sạc**; biểu tượng phích cắm biểu thị **đã cắm nguồn nhưng không sạc**, chẳng hạn pin đầy hoặc đang tạm dừng sạc. Phần trăm pin và trạng thái được lấy từ IOPowerSources. Không có tab Power hoặc thanh chỉnh âm lượng riêng.

### Các mục trong menu Notch

| Mục | Chức năng |
| --- | --- |
| **Open island / Collapse island** | Mở hoặc thu gọn island. |
| **Preview…** | Chọn và ghim một tab. |
| **Add files…** | Chọn file để thêm vào khay. |
| **Reconnect music** | Khởi động lại kết nối nhạc khi dữ liệu bị gián đoạn. |
| **Set up YouTube Skip Ad…** | Chuẩn bị tiện ích Chrome và kết nối cục bộ. |
| **Launch at login** | Bật/tắt tự mở sau khi đăng nhập. |
| **Collect screenshots · 10 seconds** | Bật/tắt tiếp nhận ảnh chụp màn hình; mặc định được bật. |
| **Open kept screenshots** | Mở thư mục ảnh chụp đã giữ lại. |
| **Move to active display** | Chuyển island tới màn hình đang chứa con trỏ. |
| **Quit Notch** | Thoát ứng dụng. |

## Khay file tạm

Kéo file hoặc thư mục từ Finder vào island để thêm vào khay. Kéo thẻ file sang ứng dụng khác để sử dụng, nhấp đúp để mở, hoặc dùng menu chuột phải để tìm trong Finder. Khi có nhiều file, cuộn khay theo chiều ngang.

Với file được kéo vào thông thường, khay lưu **tham chiếu**, không sao chép file gốc. Tham chiếu tồn tại đến khi bạn bỏ khỏi khay hoặc thoát Notch. Di chuyển hay xóa file gốc có thể khiến tham chiếu không còn dùng được.

Bấm **×**, dùng menu chuột phải hoặc chọn **Clear shelf** để bỏ tham chiếu. Thao tác này không di chuyển hay xóa file gốc. Các tham chiếu trùng nhau được bỏ qua.

## Ảnh chụp màn hình: giữ tạm 10 giây

Khi bật tiếp nhận ảnh, ảnh chụp macOS được lưu thành file qua **⌘⇧3**, **⌘⇧4** hoặc ứng dụng Chụp ảnh màn hình sẽ vào Notch trước. Khay mở nhanh với ảnh thu nhỏ và bộ đếm **10s → Desktop** riêng cho từng ảnh.

- **Không sử dụng ảnh:** sau 10 giây, ảnh được chuyển ra Màn hình nền và rời khay.
- **Mở, sao chép hoặc kéo thành công sang ứng dụng khác:** ảnh được đánh dấu **Kept** và không tự chuyển ra Màn hình nền. Có thể chọn Copy hoặc nhấn **⌘C** trên thẻ ảnh.
- **Đang kéo ảnh:** tạm hoãn chuyển file để ứng dụng nhận không bị mất đường dẫn. Hủy kéo hoặc thả lại vào island sẽ tiếp tục bộ đếm cũ, không tính là đã sử dụng.
- **Chỉ rê chuột, mở tab Files hoặc tìm ảnh trong Finder:** không hủy bộ đếm.
- **Bỏ ảnh khỏi khay:** ảnh chưa dùng vẫn được chuyển ra Màn hình nền theo hạn; ảnh đã giữ vẫn nằm trong bộ nhớ của Notch. Không thao tác nào trong hai trường hợp này xóa ảnh gốc.

Notch tạm đổi thư mục lưu ảnh chụp của macOS và tắt ảnh thu nhỏ nổi của hệ thống để tiếp nhận ảnh kịp thời. Tắt tính năng hoặc thoát bình thường sẽ khôi phục thiết lập trước đó, đồng thời chuyển ngay các ảnh chưa dùng ra Màn hình nền. Một chương trình phụ trợ khôi phục nơi lưu nếu Notch gặp sự cố; ảnh đang chờ được phục hồi vào lần mở tiếp theo. Nếu bạn tự đổi nơi lưu trong tùy chọn Chụp ảnh màn hình, Notch tôn trọng thay đổi đó và tạm dừng tiếp nhận.

Ảnh gốc và nhật ký khôi phục nằm tại:

```text
~/Library/Application Support/Notch/Screenshots/
```

Ảnh **Kept** tồn tại qua các lần mở lại ứng dụng. Nếu tên file trên Màn hình nền đã có, Notch thêm hậu tố, không ghi đè. Nếu không thể ghi ra Màn hình nền, ảnh gốc vẫn được giữ lại để thử chuyển sau. macOS có thể yêu cầu quyền truy cập thư mục Màn hình nền.

Ảnh chỉ sao chép vào clipboard, khi giữ thêm phím Control, không tạo file nên không đi qua quy trình này. File quay màn hình đi vào thư mục tiếp nhận sẽ được chuyển thẳng ra Màn hình nền, không có bộ đếm trong khay. Tính năng tiếp nhận ảnh không dùng quyền Ghi màn hình, chặn phím tắt hoặc theo dõi clipboard.

## Bỏ qua quảng cáo YouTube trên Chrome

Nút **Skip Ad** xuất hiện cạnh tiêu đề nhạc khi tab YouTube đang phát báo có nút bỏ qua khả dụng và nguồn Now Playing hiện tại là Google Chrome. Bấm từ Notch để gửi một yêu cầu tới đúng tab, video và tài liệu đang phát, không cần chuyển sang Chrome. Nút Play/Pause vẫn nằm chính giữa. Từ bản 0.8.1, Skip Ad dùng nút AppKit nhận ngay lần bấm đầu khi Notch chưa có tiêu điểm; không cần bấm trước để kích hoạt bảng.

Quảng cáo chưa cho phép bỏ qua hoặc đang đếm ngược sẽ không có thao tác này. Notch không tự bỏ quảng cáo, chặn quảng cáo, tăng tốc hoặc tua qua quảng cáo.

**Trạng thái sử dụng:** người dùng đã xác nhận bỏ qua quảng cáo thành công khi tự bấm **Skip Ad ngay trong Notch**. Các lần thử tự động trước đó có kết quả không nhất quán; đây không phải xác nhận rằng tính năng hoạt động với mọi quảng cáo hoặc mọi phiên bản YouTube.

### Cài tiện ích

1. Cài Notch vào `/Applications`, mở ứng dụng và chọn **Set up YouTube Skip Ad…**.
2. Đọc thông tin về quyền debugger; chọn **Prepare extension** nếu đồng ý.
3. Trong Chrome, mở `chrome://extensions` và bật **Chế độ dành cho nhà phát triển / Developer mode**.
4. Chọn **Tải tiện ích đã giải nén / Load unpacked**, rồi chọn thư mục:

   ```text
   ~/Library/Application Support/Notch/YouTubeExtension
   ```

5. Tải lại các tab YouTube. Tiện ích có tên **Notch · YouTube Skip Ad**.

Thư mục `Library` thường bị ẩn trong Finder. Trong Finder hoặc hộp thoại chọn thư mục của Chrome, nhấn **⌘⇧G**, dán đường dẫn trên rồi nhấn Return để mở trực tiếp.

Tiện ích chưa được phát hành trên Chrome Web Store. Chrome có thể cảnh báo đây là tiện ích dành cho nhà phát triển. Sau khi cập nhật file tiện ích, bấm **⟳ Tải lại** trên trang quản lý tiện ích và tải lại tab YouTube. Nếu có thay đổi quyền, cần xem xét và chấp nhận quyền mới trước khi dùng bản cập nhật.

Tính năng này hiện hỗ trợ trang xem video `https://www.youtube.com/watch`. Chưa hỗ trợ Safari, Edge, Firefox, Shorts, video nhúng hoặc YouTube Music. Không cần cài tiện ích nếu chỉ sử dụng điều khiển nhạc thông thường.

### Quyền truy cập và cách gửi lệnh

Tiện ích sử dụng quyền truy cập `https://www.youtube.com/*`, `nativeMessaging`, bộ hẹn giờ kết nối lại và **debugger**. Chrome không cho khai báo debugger dưới dạng quyền tùy chọn cấp trong lúc chạy; nâng cấp từ tiện ích 0.1 sang 0.2 cần đồng ý với quyền mở rộng này.

**Debugger là quyền có thể kiểm tra và điều khiển các tab trình duyệt; phạm vi quyền này không bị giới hạn ở YouTube chỉ bởi khai báo host.** Mã của Notch giới hạn việc sử dụng vào đúng tab YouTube khớp với yêu cầu, kiểm tra lại video và nút đang hiển thị, gửi một chuỗi thao tác chuột cố định rồi ngắt kết nối. Không kích hoạt tab, nhận lệnh debugger tùy ý hoặc thu thập lưu lượng mạng. Chrome có thể hiện thanh cảnh báo trong lúc kết nối. Tắt hoặc gỡ tiện ích trong Chrome để thu hồi quyền.

Tiện ích gửi mã video, tiêu đề, mã nhận diện tài liệu, trạng thái phát và khả năng bỏ qua quảng cáo tới Notch. Nó đếm các tab khác đang phát âm thanh mà không đọc tiêu đề hay URL của những tab đó. Không có máy chủ từ xa, thu thập lịch sử, truy cập cookie hoặc lọc mạng quảng cáo.

Kết nối native chỉ chấp nhận nguồn của tiện ích có ID được cố định. Các thông điệp có giới hạn kích thước được trao đổi trong thư mục cục bộ riêng tư, với quyền thư mục `0700` và file `0600`. Trạng thái hết hạn sau 4 giây, lệnh sau 3 giây. Yêu cầu trùng, tài liệu cũ, nguồn phát không khớp hoặc nhiều tab không thể phân biệt sẽ bị từ chối. Khi quảng cáo thay tiêu đề nhạc, chỉ dùng phương án nhận diện theo âm thanh nếu có duy nhất một tab YouTube đang phát âm thanh và không có tab âm thanh khác gây nhầm lẫn.

Tiện ích theo dõi cả việc chuyển bài trong danh sách phát của YouTube. Bản 0.2.1 ưu tiên mã tài liệu do Chrome cung cấp để gửi lệnh và lưu chẩn đoán bước lỗi có giới hạn trong dữ liệu cục bộ. Cấu trúc trang YouTube có thể thay đổi; nút chưa nhận diện được sẽ không được cung cấp cho đến khi tiện ích được cập nhật.

File cấu hình chương trình kết nối của Chrome nằm tại:

```text
~/Library/Application Support/Google/Chrome/NativeMessagingHosts/com.tigerkhuat.notch.youtube.json
```

Gỡ tiện ích trong Chrome để ngắt kết nối. Có thể dọn thêm thư mục tiện ích và file cấu hình kết nối ở các đường dẫn trên.

## Công nghệ và cấu trúc mã nguồn

Giao diện sử dụng SwiftUI trong một panel AppKit không tự giành quyền nhập liệu khi rê chuột. Kích thước và vị trí panel thay đổi cùng nhau trong một vòng lặp animation, giữ mép trên luôn sát màn hình. Nền đen và vùng cắt được cập nhật trong cùng lượt vẽ; chuyển động bị ngắt sẽ tiếp tục từ kích thước hiện tại. Trên màn hình không có notch, giao diện dùng dạng viên thuốc ở giữa mép trên.

Ứng dụng có thể xuất hiện trên các Space và đi cùng cửa sổ toàn màn hình. Các ứng dụng chiếm toàn màn hình theo cơ chế riêng vẫn cần kiểm tra thêm trên máy thật.

```text
Sources/Notch/
  NotchApp.swift                Vòng đời ứng dụng và menu
  LoginItemController.swift     Đăng ký, kiểm tra tự mở khi đăng nhập
  IslandWindowController.swift  Panel AppKit và vị trí trên màn hình
  IslandSurfaceView.swift       Nền đen và vùng cắt khi thay đổi kích thước
  IslandGeometry.swift          Kích thước, khoảng camera và hình học animation
  IslandModel.swift             Trạng thái giao diện, nhạc và khay file
  IslandView.swift              Giao diện SwiftUI
  ArtworkPalette.swift          Lấy màu chủ đạo và điều chỉnh độ tương phản
  ArtworkDecoder.swift          Giải mã ảnh bìa và màu trên luồng nền
  PlaybackSlider.swift          Thanh thời lượng AppKit, kéo/bấm và bàn phím
  SkipAdButton.swift            Nút Skip Ad nhận cú bấm đầu trong bảng chưa hoạt động
  TrackSkipButton.swift         Nút trước/sau nhận cú bấm đầu, không lấy tiêu điểm
  NowPlayingSnapshot.swift      Dữ liệu nhạc, thời gian và khả năng điều khiển
  NowPlayingService.swift       Luồng dữ liệu và lệnh điều khiển trình phát
  NativeMediaCommandSender.swift Gửi lệnh trực tiếp, không mở tiến trình mỗi lần bấm
  MediaEventFramer.swift        Đọc sự kiện theo khối với giới hạn kích thước
  YouTubeAdBridge.swift         Kết nối tiện ích và thao tác Skip Ad
  YouTubeProtocol.swift         Thông điệp, giới hạn và chọn đúng tab
  PowerMonitor.swift            Theo dõi nguồn điện và trạng thái sạc
  ScreenshotService.swift       Tiếp nhận ảnh, hạn chuyển file và kéo/thả
  ScreenshotStore.swift         Lưu ảnh, nhật ký và chuyển ra Màn hình nền
  ScreenshotRouting.swift       Đổi/khôi phục tùy chọn chụp màn hình
  ShelfFileDragView.swift       Thẻ file và kết quả kéo/thả
BrowserExtension/               Tiện ích Chrome, nhận diện nút và gửi thao tác
Tests/NotchTests/                Kiểm thử Swift
Tests/BrowserExtension/          Kiểm thử JavaScript với dữ liệu mô phỏng
Support/Info.plist              Cấu hình gói ứng dụng
Support/ScreenshotRecoveryMain.swift  Khôi phục nơi lưu ảnh sau sự cố
Support/YouTubeHostMain.swift    Chương trình kết nối native của Chrome
scripts/                        Script biên dịch, đóng gói, chạy và kiểm thử
Assets/AppIcon/                 Logo và tài nguyên biểu tượng
Vendor/MediaRemoteAdapter/      Mã nguồn phụ thuộc được cố định phiên bản
```

### Tích hợp Now Playing

Notch đóng gói [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) theo phiên bản ghi trong [PROVENANCE.md](Vendor/MediaRemoteAdapter/PROVENANCE.md), kèm giấy phép BSD của thành phần này. Ứng dụng chạy chương trình Perl cục bộ với framework được biên dịch từ mã nguồn, nhận các bản chụp trạng thái JSON đầy đủ theo từng dòng và gửi lệnh đã kiểm tra bằng tiến trình ngắn hạn riêng.

Bộ chuyển đổi sử dụng API MediaRemote riêng tư. Khả năng tương thích phụ thuộc vào macOS và dữ liệu/lệnh mà trình phát công bố; đây không phải tích hợp dành cho App Store. Trình phát có thể không cung cấp ảnh bìa, nghệ sĩ, thời lượng, chuyển bài hoặc tua. Dữ liệu nhạc được giữ trên máy. Vị trí phát được ước tính từ mốc thời gian và tốc độ phát, rồi đồng bộ lại khi có cập nhật. Tiến trình con dừng theo ứng dụng; kết nối lỗi sẽ thử lại với thời gian chờ tăng có giới hạn, còn lệnh có thời hạn chờ.

Điều khiển nhạc thông thường không cần tiện ích trình duyệt, quyền Tự động hóa hay Trợ năng, không giả lập phím media và không tạo tiến trình truy vấn mỗi giây. Trong môi trường phát triển bị giới hạn quyền, terminal có thể không truy cập được dịch vụ media dù bản `.app` chạy bình thường; dữ liệu trống trong môi trường đó không chứng minh rằng máy không phát nhạc.

### Biểu tượng ứng dụng

Biểu tượng được tạo từ [notch-logo.png](Assets/AppIcon/notch-logo.png). Mô tả dùng để tạo ảnh và nguồn gốc được ghi tại [Assets/AppIcon/README.md](Assets/AppIcon/README.md). Script `scripts/build-icon.sh` tạo các kích thước biểu tượng macOS từ 16 đến 1024 px và đóng gói thành `AppIcon.icns`.

Khi biên dịch trong sandbox bị giới hạn, `iconutil` có thể cần chạy ngoài sandbox để truy cập Icon Services của macOS.

## Kiểm thử

```bash
bash scripts/test.sh
node --test Tests/BrowserExtension/*.test.cjs
bash scripts/build.sh release
```

Bộ kiểm thử Swift bao gồm giải mã dữ liệu nhạc, xóa ảnh bìa cũ, nhận diện ứng dụng nguồn, đồng bộ thời gian sau khi máy ngủ, tốc độ phát, khả năng điều khiển, tua, hình học animation, khay file, nguồn điện và vị trí màn hình.

Kiểm thử ảnh chụp bao gồm mốc 10 giây, hạn riêng của từng ảnh, lưu ảnh đã dùng, hủy hoặc giữ thao tác kéo, trùng tên, lỗi ghi Màn hình nền, phục hồi ảnh không có trong nhật ký, khôi phục tùy chọn và phiên sở hữu cũ của chương trình khôi phục. Chúng dùng thư mục tạm và tùy chọn mô phỏng, không thay đổi thiết lập chụp ảnh hay ghi vào Màn hình nền thật.

Kiểm thử tiện ích dùng DOM và API Chrome mô phỏng để kiểm tra nút khả dụng, yêu cầu hết hạn, chuyển video/tài liệu, từ chối tab không khớp, chuỗi bấm duy nhất, giải phóng thao tác chuột khi lỗi, ngắt debugger và chẩn đoán lỗi. Các kiểm thử này không thay thế hoàn toàn việc thử quảng cáo thật; việc được phát quảng cáo còn phụ thuộc tài khoản, video và phiên YouTube.

GitHub Actions chạy kiểm thử Swift, kiểm thử tiện ích và đóng gói bản release trên macOS.

### Các tình huống cần kiểm tra trên máy thật

- Rê chuột vào/ra nhanh và ngắt animation giữa chừng: không kẹt bảng hoặc xuất hiện khe hở với mép trên.
- Đổi bài hoặc ảnh bìa: màu cụm vạch nhạc và thanh thời lượng cập nhật, ảnh quá tối hoặc không có ảnh vẫn dễ đọc.
- Bấm/kéo thanh thời lượng, tua bằng bàn phím, đổi bài giữa lúc kéo: không gửi lệnh tua nhầm sang bài mới.
- Nút Play/Pause nằm giữa; ảnh bìa và tiêu đề dài không đẩy lệch hàng điều khiển.
- Phát nhạc từ Music, Spotify và trình duyệt: ảnh bìa, tiêu đề, tạm dừng, tiếp tục, tua và các nút không được hỗ trợ.
- Bỏ qua quảng cáo thật từ Notch khi đang xem YouTube, chuyển bài trong danh sách phát và mở nhiều tab âm thanh.
- Kéo nhiều file từ Finder vào island thu gọn, sau đó kéo sang ứng dụng khác.
- Chụp ảnh, kiểm tra bộ đếm, tự chuyển sau 10 giây và giữ lại sau khi mở/sao chép/kéo thành công.
- Hủy kéo ảnh, chụp liên tiếp, thoát khi còn ảnh chờ và kiểm tra nơi lưu đã được khôi phục.
- Cắm/rút sạc, phân biệt đang sạc với tạm dừng sạc.
- Chuyển màn hình, ngắt màn hình ngoài, đổi Space, ngủ/thức và sử dụng toàn màn hình.
- Bật Giảm chuyển động; kiểm tra nội dung không che camera.

## Hướng phát triển

1. Tiếp tục tinh chỉnh animation, vùng rê chuột, thao tác bàn phím và hành vi trên nhiều màn hình.
2. Bổ sung tùy chọn hiển thị và tương tác.
3. Theo dõi thay đổi của macOS, trình phát và giao diện YouTube để duy trì khả năng tương thích.

Ứng dụng không yêu cầu quyền Trợ năng, Ghi màn hình hoặc Tự động hóa. Quyền debugger của tiện ích Chrome chỉ phục vụ tính năng Skip Ad như mô tả ở trên.
