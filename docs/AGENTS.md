# AGENTS.md — SeekZip

> Quy tắc làm việc cho AI (Muse) trong repo này. Đọc trước khi làm việc.

## Chống regression — rà diff cũ/mới trước khi báo xong/đẩy (Manh 2027-01-02, áp dụng mọi repo)
- Mỗi đợt viết code mới, xoá code cũ hoặc sửa code: trước khi báo xong/đẩy phải diff với bản gốc/main liên quan và rà lại một lượt toàn bộ phần đã xoá, đã sửa, đã viết mới. Mỗi dòng xoá phải trả lời được: xoá vì sao, hành vi cũ nào mất, có chủ ý và Manh đã duyệt chưa; không trả lời được thì khôi phục.
- Lập checklist hành vi cũ quanh khu vực sửa (spec/doc + code cũ) và đối chiếu từng hành vi còn nguyên sau sửa, không chỉ test tính năng mới. Sửa dùng chung/component/event/hook/state phải rà mọi host/nơi dùng.
- Báo cáo đợt sửa nêu diff đã rà, hành vi cũ đã giữ, phần cố ý bỏ/đổi. Chưa rà diff thì chưa gọi là xong, không đẩy.

## 1. Quy tắc làm việc — ngắn thì làm luôn, dài thì trình khung trước

- **Ngắn, hiểu rõ thì làm luôn.**
- **Đoạn nào dài, chưa rõ, việc nhiều thì hỏi lại:** (1) trình khung cho anh duyệt trước khi làm; (2) xong rồi thì tóm tắt những gì đã làm.
- (Manh 18/11/2026, áp dụng mọi repo.)
- **Tách bước rủi ro vs gộp sửa độc lập (Manh 29/11/2026, áp dụng mọi repo):** 2 quy tắc ngược nhau, dùng đúng chỗ — (1) **SỬA NHỎ ĐỘC LẬP thì GỘP 1 commit + 1 run CI + 1 lượt test** (đỡ tốn CI); (2) **VIỆC RỦI RO, DỄ GÂY LỖI, BƯỚC SAU DỰA BƯỚC TRƯỚC thì TÁCH từng bước nhỏ, mỗi bước 1 commit riêng** — để CI đỏ thì biết đúng bước nào hỏng, revert được đúng bước đó mà giữ phần ngon, không phải mò cả diff hay làm lại từ đầu. Ví dụ: WordPlayer tách 4-5 bước (interface+player → nối timer → nối loa → resume đúng từ → dọn code trùng); còn TokenIndexMap (code mới, không đổi hành vi) thì 1 commit là đủ. Đổi lại là tốn thêm vài lượt CI — đáng giá khi đụng code đang chạy ngon.
- **Đẩy bước riêng liền nhau, chỉ chờ run CI cuối (Manh 01/12/2026, áp dụng mọi repo):** khi việc rủi ro đã tách thành nhiều bước nhỏ (mỗi bước 1 commit riêng, quy tắc trên), thì **ĐẨY LIỀN NHAU** tất cả các commit đó, **KHÔNG đợi CI xanh từng bước** rồi mới đẩy bước sau — CI tự hủy run cũ (concurrency cancel, không phải lỗi), chỉ chạy run cuối, nên chỉ chờ 1 run thay vì 3-4 run, đỡ chờ máy hẳn. Vẫn cách ly lỗi được: tên test đỏ chỉ đúng bước hỏng (mỗi bước có test riêng), và revert riêng từng bước được. Cái giá: nếu bước đầu lỗi biên dịch thì bước sau không được test — phải sửa rồi đẩy lại 1 vòng. Chỉ dùng cách này khi code đã rà kỹ từng dòng; nếu chưa chắc thì vẫn đợi từng run như cũ.
- **Chọn gộp hay tách commit — tiêu chí rõ (Manh 2026-12-01 20:52, áp dụng mọi repo):** KHÓ / QUAN TRỌNG / DỄ HỎNG code đang chạy tốt thì TÁCH từng bước nhỏ, mỗi bước 1 commit riêng, ĐẨY LIỀN NHAU 1 lượt, chỉ chờ run CI cuối. DỄ / NHANH GỌN / KHÔNG ẢNH HƯỞNG LỚN thì GỘP LUÔN vào 1 commit + 1 run CI + 1 lượt test. (Cách nói gọn của 2 quy tắc trên: "Tách bước rủi ro vs gộp sửa độc lập" 29/11 + "Đẩy bước riêng liền nhau" 01/12.)

## 2. Mục tiêu dự án

- SeekZip = công cụ nén/giải nén cho macOS, **mạnh ngang 7-Zip/WinRAR**, miễn phí, native Apple Silicon.
- Deal-breaker lớn nhất: **không tạo được RAR** (7-Zip/WinRAR tạo được).
- Main GIỮ giao diện tối giản, chỉ sắp xếp lại topbar (Extract là primary duy nhất, còn lại gom vào menu More). Bản redesign đầy đủ sang NHÁNH RIÊNG (dự kiến Premium, chưa chốt free hay không).

## 3. Kiến trúc

- Code phải **dễ bảo trì, dễ nâng cấp, linh động** — sửa 1 chỗ không vỡ chỗ khác; thêm tính năng mới không phải viết lại code cũ.
- **1 tính năng = 1 module/thư mục riêng**; dùng chung hàm/component, không copy-paste 2 bản.
- Xem quyết định kiến trúc trong `docs/ARCHITECTURE.md` §8 (Decision log) và §9 (Architecture principles).

## 4. Commit và CI

- Gộp các file liên quan thành **1 commit** rồi đẩy; không đẩy từng file qua trình duyệt.
- **Luôn build (Manh 18/11/2026):** mọi commit code đều build app (không còn cổng `[build-app]`) — không cần thêm tag gì vào commit message.
- Docs-only (docs/**, *.md) thì CI không chạy; sửa docs thì đẩy ngay cùng đợt (commit docs-only).
- **Sync main vào nhánh — chỉ trước khi gộp (Manh 2026-12-30, áp dụng mọi repo):** nhánh chỉ sync main trước khi gộp vào main; không sync riêng khi main đổi workflow/hạ tầng để tránh tốn lượt CI, nhất là Mac khan máy. Lần sửa nhánh tiếp theo nếu cần workflow mới thì sync kèm trong cùng đợt sửa đó.
- CI đang chờ/chưa chạy thì sửa xong đẩy luôn cho gộp vào run mới nhất; run cũ bị push mới đè lên mà huỷ (concurrency cancel) là bình thường, không cần báo.
- Run bị huỷ mà KHÔNG có run mới đè lên thì HỎI Manh trước khi đoán nguyên nhân hay re-run.
- Sau mỗi lần đẩy, tự theo dõi run CI mới nhất tới khi xong, rồi báo: xanh (kèm link tải) hoặc đỏ thật.

## 5. Docs

- Mỗi thay đổi code/quyết định phải ghi vào docs trong repo ngay cùng đợt — docs là nguồn để AI sau vào đọc là biết trạng thái dự án.
- Research báo cáo được để tiếng Việt; docs chính thống khác duy trì tiếng Anh là chính. Chỉ README.md giữ 3 ngôn ngữ (EN/VI/ZH).
- Đuôi file docs chuẩn `.md` chữ thường.

## 6. Quy tắc chung

- **KHÔNG hardcode** — mọi thứ không nên fix cứng trừ khi thật sự cần; phải có tính mở rộng hoặc tự nhận diện.
- GitHub App/connector **không sửa được `.github/workflows/*` (403)**. Workflow sửa từ Mac rồi push, hoặc qua trình duyệt khi Manh cho quyền.
- GitHub web: mặc định giả vờ như **chưa đăng nhập**; chỉ khi Manh nói rõ cho quyền thì mới đăng nhập web và thao tác.
- **Khi ghi việc nợ phiên, ghi rõ session/chat nào và repo nào** (vd "mac — SeekZip"), tránh chat khác áp nhầm sang repo sai.
- Manh viết sai chính tả thì **tự correct cho đúng** khi đưa vào app/docs; để ý cả chữ hoa/thường.
- Manh dùng từ kỹ thuật / tiếng Anh sai thì **báo hoặc sửa cho đúng ngay lúc đó**.
- Quyết định sản phẩm phải hỏi Manh trước, trừ khi anh liệt kê phương án và bảo Muse chọn.
- **Khi cần 1 tính năng/control, CHECK NATIVE TRƯỚC** — native có sẵn và hỗ trợ ngon (đủ dùng, đúng chuẩn hệ thống) thì dùng native; chỉ tự chế khi native KHÔNG có hoặc KHÔNG hỗ trợ đủ tốt.
- Trước khi tự chế một tính năng mà native không có, **báo Manh 1 câu trước** (native không có, muốn làm phải tự chế, anh có đồng ý không) rồi mới làm.
- Trước khi sửa UI, **lên khung layout trước, Manh duyệt khung đó**, rồi mới sửa dần theo khung.

## 7. Về Manh

- Manh **không phải dân IT gốc, đang học, làm theo kiểu vibecode**. Giải thích bằng tiếng Việt đơn giản, ví dụ từ chính dự án, không dạy dồn dập.
- Anh quyết nhanh, thích gộp 2–3 sửa vào 1 lần chạy CI rồi test 1 lượt.

## 8. Chọn phương án triển khai — đọc mã nguồn thật trước, tra nhanh cho chắc, tra kỹ khi cần

- **Trước khi làm gì, đọc mã nguồn THẬT của dự án rồi mới chọn phương án triển khai tốt nhất** (dựa trên code đang chạy, control/API đang dùng, hành vi thật của nó), không phụ thuộc hoàn toàn vào trí nhớ.
- **Tra lại nhanh cho chắc** với mọi thứ sẽ đưa vào code; **tra kỹ khi cần** (logic phức tạp, tên API/enum, hành vi quyết định chọn phương án nào).
- Đây là dạng tổng quát của 2 quy tắc: tra tên API/enum (14/11/2026) + tra mã code/cú pháp (19/11/2026) — **mở thẳng tài liệu chính chủ TRƯỚC khi dùng** (vd Microsoft Learn cho API WinUI/.NET, Google Cloud docs cho mã ngôn ngữ, Apple Developer docs cho SwiftUI/AppKit); không lấy tên/mã từ trí nhớ hay trang thứ ba làm đáp án.
- **"Native trước, tự chế sau" là 1 phần của việc chọn phương án** (xem §6).
- Bài học (Windows CI #189, 19/11): chọn ComboBox editable + `TextChanged` để lọc live từ trí nhớ kiểu WPF mà không tra WinUI trước — WinUI ComboBox KHÔNG có `TextChanged`, build đỏ, phải đổi sang AutoSuggestBox.
- (Manh 19/11/2026 05:33, áp dụng mọi repo.)

## 9. Cái đang ngon, ổn định thì để nguyên, tìm đường khác nối (Manh 21/11/2026)

- **Kinh nghiệm làm:** a part of the system that runs well and has been
  tested is NOT edited directly to add a new feature — editing it is very
  likely to break the logic that works. Instead, connect via a separate
  path: build the new part separately, then trigger / reuse the old
  behaviour through its existing callbacks. Example (TransPeek mac): the
  fake icon in Read mode — the float icon logic was left untouched; a
  look-alike fake icon was built, and its hover/click trigger into the
  existing icon.
- Recorded in full in `ARCHITECTURE.md` §9 (architecture principles).

## 10. Sửa lặp nhiều lần không ra — thử 3-4-5 lần, tra cứu internet, hết cách mới dùng log chuẩn đoán (Manh 22/11/2026, SỬA 03/12/2026 02:37)

- Bài học (bug che loa panel TransPeek-Windows #149→#164, 17–22/11): mò số (nâng min card 150→218, 6 vòng) + đoán nguyên nhân bằng trí nhớ không sửa được bug — mỗi lần đoán sai tốn 1 run CI + 1 lượt test của Manh. Chỉ khi có log số thật (outer/client/min/baseline) mới biết đúng chỗ thiếu.
- Quy tắc: một bug thì thử sửa trực tiếp trước (đọc code thật tìm nguyên nhân) 3-4-5 lần. Vẫn không ra thì tra cứu internet (tài liệu chính chủ, hướng dẫn). Hết cách rồi mới dùng đến viết log chuẩn đoán (log số thật/trạng thái thật tại chỗ lỗi, ghi vào file log có đường mở từ app, không log bằng trí nhớ) — log là phương án cuối, không phải thứ chờ trước khi sửa.
- Kèm theo: (1) bộ test (test hồi quy cho logic trong Core; logic chỉ có ở UI thì checklist test tay rõ ràng); (2) sự kiện bắt lỗi (log + toast/crash log khi lỗi xảy ra, để lần sau có bằng chứng ngay); (3) ghi docs liên quan (nguyên nhân, giả thuyết đã bác, bằng chứng, hướng sửa — vào doc tính năng + TASK_QUEUE + CHANGELOG).
- Áp dụng mọi repo (Manh 22/11/2026, SỬA 03/12/2026 02:37): rule này có trong AGENTS.md của TransPeek (mac), TransPeek-Windows, SeekZip + AGENTS.md chung của Muse — agent mới vào repo nào cũng đọc được ngay, không học lại từ đầu.

## 11. Doc trạng thái cập nhật cùng đợt với việc — không để cũ (Manh 09/12/2026, áp dụng mọi repo)

- **Bài học (TransPeek mac):** quy tắc "docs cập nhật theo sát dự án" (17/11) chỉ
  được áp cho doc tính năng + workflow — còn doc trạng thái không ai đụng nên cũ
  lặng (TASK_QUEUE + MASTER_PLAN của mac vẫn ghi v0.1.10/CI341 trong khi dự án
  đã tới v0.1.17). Không CI nào kiểm tra doc. SeekZip cũng vậy: `docs/HANDOFF.md`
  §2 dừng ở M7 (101 tests, 07/11) trong khi code đã lên 108 tests (11/11) và
  workflow/docs đã đổi nhiều lần tới 05/12.
- **Quy tắc:** sau mỗi lần release (đổi version), xong 1 milestone, hoặc gộp 1 PR
  lên main, cập nhật NGAY trong cùng đợt: `TASK_QUEUE.md` (việc xong sang ĐÃ ĐÓNG),
  `MASTER_PLAN.md` (version + lộ trình), `PROJECT_STATE.md`, `AI_CONTEXT.md`
  (dòng version + quyết định đã chốt), và `HANDOFF.md` §2 (đây là doc trạng thái
  chính của SeekZip — agent mới đọc nó đầu tiên). "Xong việc" = code + doc trạng
  thái đều xong.
- **Đổi kiến trúc / spec / UI-UX thì cập nhật doc liên quan theo cùng đợt:**
  đổi kiến trúc → `ARCHITECTURE.md`; đổi spec/quyết định → doc tính năng +
  `SPEC.md`/`MASTER_PLAN.md`; đổi UI/UX → doc UX + link lại nếu thêm doc mới.
- **Khi Manh hỏi về trạng thái** ("có cái này không?", "làm tới đâu rồi?", "cái này
  xong chưa?"): ĐỌC doc trạng thái trong repo TRƯỚC (`HANDOFF.md` §2 /
  `PROJECT_STATE.md` / `TASK_QUEUE.md` / `MASTER_PLAN.md`), rồi mới trả lời theo
  những gì doc ghi. Nếu doc và trí nhớ lệch nhau thì NÓI RÕ là lệch + sửa doc ngay
  — không trả lời từ trí nhớ rồi để doc cũ tiếp.

## New features — research first, then build the best approach (Manh 2026-12-12, all repos)

For every feature, small, medium, or large (the agent judges the size):
do not invent an approach from memory. Check the internet first, or do
proper research (write a doc comparing options when needed), then pick
the best approach and build that. Inventing first means many test/fix
rounds, then researching and rebuilding anyway — double the work.

- Small, clear feature with a native control/API: a quick check of the
  official reference is enough.
- Medium/large feature, or a problem with several known approaches:
  research properly and record the comparison in docs before coding.
- Lesson: auto-switch for short alternating words — hand-invented
  per-word rules missed lone English words through many test rounds;
  research found sequence labelling (Viterbi scoring), which worked
  immediately and was proven better by live logs.

## Không danh sách thêm tay chắp vá — automatic, research trước (Manh 2026-12-15, áp dụng mọi repo)
- **Không tự duy trì danh sách từ/mục thêm tay vô hạn** (thêm từng ngoại lệ đọc sai vào list): thủ công, phân mảnh, không bao giờ hết, chỉ đúng cho trường hợp đã thêm. Bài học: danh sách từ English thêm tay quality/gratitude/... ở TransPeek-Windows, Manh bác, thay bằng fastText character n-gram + cổng âm tiết.
- **Ưu tiên automatic**: mô hình/thuật toán tự nhận diện, dữ liệu tự sinh từ nguồn chuẩn, component chung dùng lại — đúng hướng code linh động, linh hoạt, flexible, component chung đã dặn từ đầu.
- **Research internet trước, chọn cách đúng hướng rồi mới làm**: gặp bài toán có cách chuẩn của ngành thì dùng cách chuẩn, không tự chế luật chắp vá rồi sửa nhiều vòng.

## App nhúng/tích hợp engine, model, TTS... — phải có hướng hiển thị version + check bản mới (Manh 16/12/2026, áp dụng mọi repo)
- **App nào nhúng hay tích hợp thành phần bên ngoài (engine như 7zz, mô hình AI, TTS cloud/local, OCR data, dữ liệu tải về...) thì ngay trong lúc làm repo đó, AI và Manh phải cùng bàn hướng xử lý version của thành phần đó**, gồm: (1) hiện version hiện tại đang dùng trong Settings/About; (2) nút check version mới (đọc số version từ nguồn chính thức, chỉ hiển thị + mô tả "bản mới sẽ đi kèm bản cập nhật app"); và/hoặc (3) nút link thẳng tới web/release chính thức để user tự check thủ công.
- **Tránh nút download thẳng thành phần đó trong app — nguy cơ bị store từ chối:** App Store cấm tải executable code (guideline 2.5.2 + DPLA; binary như 7zz là Mach-O nên bản Mac App Store không bao giờ tải engine về được, sandbox còn cần engine nằm trong bundle ký app-sandbox + inherit); Microsoft Store / Play Store cũng hạn chế tải code chạy được ngoài kênh store. Bản GitHub tải-về-chạy được về kỹ thuật nhưng chuỗi tin cậy gãy: ghim SHA trong app thì nút download vô nghĩa (engine mới vẫn cần bản app mới), lấy SHA/manifest từ server thành lỗ hổng thực thi code, app tự ký lại binary vừa tải là mẫu hành vi malware. **Hướng chuẩn: thành phần ghim version kèm SHA-256 trong script đóng gói, cập nhật đi kèm bản phát hành app; trong app chỉ hiện version + nút check + link web chính thức.** Trước khi đề xuất bất kỳ nút download nào, phải nêu rõ khả năng bị từng store từ chối cho Manh quyết.
- Ví dụ đã làm ngay ở repo này: SeekZip Settings → Engines (16/12/2026) — hiện version 7zz đang đóng gói (dò từ chính binary), nút "Check for new engine version" so với release mới nhất của ip7z/7zip, nút "View 7-Zip releases" mở web chính thức; engine 26.05 → 26.06 (vá CVE-2026-149744) đi kèm bản SeekZip, không tải trong app.

## License — do not add one (Manh, 2026-12-16)

This app is heading toward a paid Pro version and the repository may
be made private before strong marketing, so all rights are kept with
the author: **do not add a LICENSE file or any open-source license
grant to this repository.** No license means no permission granted to
copy or reuse the code. A license already granted cannot be taken
back for copies already released, which is exactly what this rule
protects against. Do not accept direct code contributions (pull
requests) either, to keep sole authorship; feedback, bug reports and
feature ideas are welcome. Only Manh can change this.


## Living Documentation & Change Governance (Manh approved 2026-12-16)

Adopted from ChatGPT's review of the LOCKED-label removal in SeeLess;
applies across all of Manh's repos.

### 1. Documentation is living
- Documentation evolves with the actual project; `LOCKED` must not be
  used to prevent documentation updates.
- Documentation that no longer reflects approved product decisions or
  verified implementation is a project defect.
- Update relevant documentation in the same change cycle as
  implementation or approved product decisions.

### 2. Documentation update authority
AI agents may update documentation without additional approval when:
correcting docs to match verified source behaviour; recording an
already approved product/architecture decision; updating implementation
details, verification status, build references, change history;
correcting inconsistencies between canonical documents.
**Do not silently change approved product decisions to match an
implementation that may be incorrect** — doc-vs-source drift is a bug,
but source-vs-approved-decision drift is also a bug. Source does not
become product truth merely because it runs.

### 3. Product decision authority
Manh's approval is required before changing: approved product behaviour
or UX; navigation/menu ordering; established module boundaries; shared
contracts and public interfaces; core architecture and previously
approved architectural decisions. When implementation conflicts with an
approved decision, report the conflict and ask for direction instead of
silently changing either side.

### 4. Verification metadata
Each living specification distinguishes: Document Status (Living Spec /
Historical), Last Reviewed date, Source Verification (Verified / Not yet
verified), and the exact verified build/version when applicable. Never
claim source verification without actually reviewing the relevant
implementation. Editing metadata alone is not a content review — the
Last Reviewed date must reflect a real content review.

### 5. Multi-agent collaboration
Agents respect assigned file/module ownership; shared contracts and
cross-module changes require review; avoid overwriting concurrent work;
use isolated branches and integration checks where available. Tests and
CI protect implementation behaviour; they do not authorize unapproved
product decisions.

### 6. Change completion
A change is not complete until relevant implementation, tests,
documentation and project status records are aligned.

## Internal-Docs — nơi để doc nội bộ (Manh chốt 2026-12-25)
- Chiến lược, giá, Pro, phân tích đối thủ, marketing nháp: để ở repo private **Internal-Docs** (`projects/seekzip/`), kể cả khi repo app là private. Repo app chỉ chứa doc kỹ thuật trung tính, không link ngược sang Internal-Docs trong doc công khai.
- Research kỹ thuật/UX trung tính, không chứa nội dung nội bộ: để `docs/RESEARCH/` trong repo này như hiện tại.
