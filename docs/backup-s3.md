# Sao lưu ra Amazon S3 (MySQL + MinIO)

Giải quyết giới hạn cũ: bản sao lưu nằm trên chính máy ảo, mất VM là mất cả dữ liệu lẫn bản sao lưu,
và nội dung file trong MinIO chưa được sao lưu.

## 1. Cách hoạt động

```mermaid
flowchart LR
    subgraph VM[EC2 qlsv-server]
        DB[(mysql)] -->|backup.sh: mysqldump| F1[backups/qlsv_*.sql]
        MN[(minio)] -->|backup-minio.sh: tar.gz| F2[backups/minio_*.tar.gz]
        F1 --> CLI[amazon/aws-cli<br/>IAM role của EC2]
        F2 --> CLI
    end
    CLI -->|s3 cp, kiểm tra kích thước| S3[(S3 bucket riêng<br/>chặn truy cập công khai<br/>mã hóa SSE-S3)]
    S3 -->|restore-s3.sh| VM2[VM hiện tại hoặc VM mới]
```

| Script | Việc |
|---|---|
| `scripts/backup-minio.sh` | Dừng `minio` vài giây, nén toàn bộ `/data` ra `backups/minio_<ngày>_<giờ>.tar.gz`, bật lại |
| `scripts/restore-minio.sh <file>` | Ghi đè dữ liệu MinIO bằng file nén (hỏi `YES`; chặn file có đường dẫn `/` hoặc `..`) |
| `scripts/backup-s3.sh [--no-minio]` | Chạy `backup.sh` + `backup-minio.sh`, chép lên `s3://<bucket>/qlsv/<năm>/<tháng>/`, so kích thước trên S3 với trên máy, xóa bản trên máy cũ hơn 7 ngày |
| `scripts/restore-s3.sh --list` | Liệt kê các bản trên S3 |
| `scripts/restore-s3.sh [--main] <đường-dẫn>` | Tải về rồi gọi `restore.sh` (file `.sql`) hoặc `restore-minio.sh` (file `.tar.gz`) |

- AWS CLI chạy trong container `amazon/aws-cli` (không cần cài trên VM), dùng **IAM role** gắn vào EC2:
  không có access key nào trên máy hay trong Git.
- Cấu hình trong `.env` của server: `BACKUP_S3_BUCKET` (bắt buộc), `BACKUP_S3_PREFIX` (mặc định `qlsv`),
  `AWS_REGION` (mặc định `ap-southeast-2`).

## 2. Chuẩn bị trên AWS (làm một lần, người giữ tài khoản AWS)

Chạy trong **AWS CloudShell** (region Sydney). Thay `<ten-bucket>` bằng tên duy nhất, ví dụ `qlsv-backup-nhom5-2026`.

```bash
B=<ten-bucket>
R=ap-southeast-2
aws s3api create-bucket --bucket $B --region $R --create-bucket-configuration LocationConstraint=$R
aws s3api put-public-access-block --bucket $B --public-access-block-configuration \
  BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-encryption --bucket $B --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
# Tự xóa bản sao lưu cũ hơn 30 ngày để không tốn tiền lưu trữ
aws s3api put-bucket-lifecycle-configuration --bucket $B --lifecycle-configuration \
  '{"Rules":[{"ID":"expire-30d","Status":"Enabled","Filter":{"Prefix":"qlsv/"},"Expiration":{"Days":30}}]}'

# Cấp quyền tối thiểu cho role của EC2 (qlsv-ec2-logs): chỉ đọc/ghi thư mục qlsv/ của bucket này
aws iam put-role-policy --role-name qlsv-ec2-logs --policy-name qlsv-backup-s3 --policy-document "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [
    {\"Effect\": \"Allow\", \"Action\": [\"s3:PutObject\", \"s3:GetObject\"], \"Resource\": \"arn:aws:s3:::$B/qlsv/*\"},
    {\"Effect\": \"Allow\", \"Action\": \"s3:ListBucket\", \"Resource\": \"arn:aws:s3:::$B\", \"Condition\": {\"StringLike\": {\"s3:prefix\": \"qlsv/*\"}}}
  ]
}"
```

Role không có quyền `s3:DeleteObject`: nếu máy ảo bị chiếm quyền, kẻ tấn công không xóa được bản sao lưu cũ.

## 3. Dùng trên server

```bash
cd ~/qlsv
echo 'BACKUP_S3_BUCKET=<ten-bucket>' >> .env
bash scripts/backup-s3.sh                 # sao lưu MySQL + MinIO lên S3
bash scripts/restore-s3.sh --list         # xem các bản trên S3
```

**Sao lưu tự động mỗi ngày lúc 02:00 (giờ máy chủ, UTC)** bằng cron:

```bash
( crontab -l 2>/dev/null; echo '0 2 * * * cd $HOME/qlsv && bash scripts/backup-s3.sh >> backups/cron.log 2>&1' ) | crontab -
crontab -l
```

Máy chủ chỉ bật khi demo nên cron chỉ chạy khi máy đang bật; trước khi Stop máy nên chạy tay `bash scripts/backup-s3.sh`.

## 4. Kịch bản kiểm chứng (khôi phục từ S3 sau sự cố)

| Bước | Thao tác | Kết quả mong đợi |
|---|---|---|
| 1 | Tải lên một tài liệu thử (trang Tài liệu), ghi số sinh viên | Tải xuống được tài liệu |
| 2 | `bash scripts/backup-s3.sh` | 2 file lên S3, kích thước khớp |
| 3 | Giả lập sự cố: xóa 1 sinh viên qua API; xóa dữ liệu MinIO; xóa `backups/` trên máy | Thiếu 1 sinh viên, tải tài liệu lỗi |
| 4 | `bash scripts/restore-s3.sh --list` rồi `bash scripts/restore-s3.sh --main <file .sql>` | Số sinh viên trở lại |
| 5 | `bash scripts/restore-s3.sh <file .tar.gz>` | Tải xuống tài liệu được, nội dung đúng |

### Kết quả chạy thử trên môi trường giả lập (17/12/2026)

Chạy toàn bộ kịch bản trên Docker (app + MySQL 8.4 + MinIO) với một MinIO thứ hai đóng vai S3
(`S3_ENDPOINT_URL`), để kiểm tra script trước khi chạy trên AWS:

| Bước | Kết quả |
|---|---|
| Trước sự cố | 18 sinh viên, tải tài liệu `HS-TEST` HTTP 200 |
| `backup-s3.sh` | `qlsv_20261217_152157.sql` (12 132 byte) và `minio_20261217_152157.tar.gz` (4 888 byte) lên S3, kích thước khớp |
| Sau sự cố | 17 sinh viên (`DELETE` 204), tải tài liệu HTTP 500, không còn file sao lưu trên máy |
| `restore-s3.sh` MinIO | Tải tài liệu HTTP 200, nội dung trùng file gốc |
| `restore-s3.sh --main` MySQL | 18 sinh viên, `/health` UP |
| `restore-s3.sh` (chế độ thử) | Khôi phục vào `qlsv_restore_test`, DB chính không đổi |

### Kết quả trên AWS

Chạy ngày **23/12/2026** trên `qlsv-server` (bucket `qlsv-backup-415248230077`, Sydney), lệnh gửi qua SSM từ CloudShell.

| Bước | Kết quả |
|---|---|
| `backup-s3.sh` (09:11:52 UTC) | Lên S3: `qlsv/2026/12/qlsv_20261223_091152.sql` (11 875 byte) và `minio_20261223_091152.tar.gz` (4 926 byte) |
| `restore-s3.sh --list` | Thấy đủ 2 file trên S3 |
| `restore-s3.sh 2026/12/qlsv_20261223_091152.sql` (chế độ thử) | Tải từ S3, khôi phục vào `qlsv_restore_test`: "Restore thanh cong" |
| So sánh | DB chính `educaze_hibernate`: 18 sinh viên, 3 lớp, 3 tài khoản. DB khôi phục `qlsv_restore_test`: 18 sinh viên, 3 lớp, 3 tài khoản. Khớp |

Kịch bản đầy đủ có xóa dữ liệu rồi khôi phục DB chính (`--main`) đã kiểm chứng trên máy cục bộ ngày 17/12 (bảng trên) và trên AWS ngày 11/11 (`backup-restore-test.md`).
Trên AWS ngày 23/12 chỉ khôi phục vào DB thử để không đụng dữ liệu demo đang chấm.

## 5. Giới hạn

- MinIO bị dừng vài giây khi sao lưu/khôi phục (chức năng Tài liệu tạm lỗi trong lúc đó).
- Bucket cùng region với máy chủ; nếu cả region Sydney gặp sự cố thì bản sao lưu cũng không dùng được.
- Sau khi chấm: xóa bucket (`aws s3 rb s3://<ten-bucket> --force`) và policy `qlsv-backup-s3` của role.
