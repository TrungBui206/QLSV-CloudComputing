// Kiểm thử tải QLSV bằng k6: đăng nhập rồi lấy danh sách sinh viên.
// Chạy:  bash loadtest/run-k6.sh http://<IP-hoac-ten-mien>      (Linux/macOS/Git Bash)
//        loadtest\run-k6.cmd http://<IP-hoac-ten-mien>          (Windows)
// Biến môi trường:
//   BASE_URL   địa chỉ ứng dụng, ví dụ http://15.135.192.242 (bắt buộc)
//   K6_USER    tài khoản đăng nhập (mặc định: lecturer, tài khoản demo)
//   K6_PASS    mật khẩu (mặc định: mật khẩu demo trong README mục 5)
//   VUS        số người dùng ảo chạy đồng thời (mặc định 10)
//   DURATION   thời gian giữ tải (mặc định 3m)
// run-k6.sh chạy lần lượt 1 (thử nhanh), 10, 50, 100 VU để có bảng kết quả theo từng mức.
import http from 'k6/http';
import { check, sleep, fail } from 'k6';
import { Trend, Rate } from 'k6/metrics';

const BASE_URL = (__ENV.BASE_URL || '').replace(/\/+$/, '');
const USER = __ENV.K6_USER || 'lecturer';
const PASS = __ENV.K6_PASS || 'Lecturer@Demo2026';
const VUS = parseInt(__ENV.VUS || '10', 10);
const DURATION = __ENV.DURATION || '3m';

if (!BASE_URL) {
  throw new Error('Thieu BASE_URL, vi du: BASE_URL=http://1.2.3.4');
}

// Thời gian phản hồi riêng cho từng loại request, để biết request nào chậm
const loginTime = new Trend('qlsv_login_ms', true);
const listTime = new Trend('qlsv_list_students_ms', true);
const searchTime = new Trend('qlsv_search_students_ms', true);
const appErrors = new Rate('qlsv_errors');

// Mỗi mức tải giữ 3 phút để CloudWatch (chu kỳ 5 phút, hoặc 1 phút nếu bật detailed monitoring)
// kịp ghi nhận CPU. Chạy từng mức riêng nên kết quả không bị trộn giữa các mức.
export const options = {
  scenarios: {
    students: { executor: 'constant-vus', vus: VUS, duration: DURATION },
  },
  thresholds: {
    // Ngưỡng mục tiêu của nhóm (không phải yêu cầu của đề): 95% request dưới 1 giây, lỗi dưới 1%
    http_req_duration: ['p(95)<1000'],
    qlsv_errors: ['rate<0.01'],
  },
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'max'],
};

const JSON_HEADERS = { 'Content-Type': 'application/json' };

function login() {
  const res = http.post(
    `${BASE_URL}/api/auth/login`,
    JSON.stringify({ username: USER, password: PASS }),
    { headers: JSON_HEADERS, tags: { name: 'POST /api/auth/login' } },
  );
  loginTime.add(res.timings.duration);
  const ok = check(res, { 'login 200': (r) => r.status === 200 });
  appErrors.add(!ok);
  if (!ok) {
    return null;
  }
  return res.json('data.accessToken');
}

export function setup() {
  const health = http.get(`${BASE_URL}/health`);
  if (health.status !== 200) {
    fail(`/health tra ${health.status}, kiem tra lai BASE_URL va server`);
  }
  if (!login()) {
    fail('Dang nhap that bai, kiem tra K6_USER / K6_PASS');
  }
}

// Mỗi người dùng ảo (VU) đăng nhập một lần rồi dùng lại token (giống người dùng thật),
// đăng nhập lại khi token hết hạn hoặc bị từ chối.
let token = null;

export default function () {
  if (!token) {
    token = login();
    if (!token) {
      sleep(1);
      return;
    }
  }
  const auth = { headers: { Authorization: `Bearer ${token}` } };

  const list = http.get(`${BASE_URL}/api/students`, { ...auth, tags: { name: 'GET /api/students' } });
  listTime.add(list.timings.duration);
  const listOk = check(list, { 'list 200': (r) => r.status === 200 });
  appErrors.add(!listOk);
  if (list.status === 401) {
    token = null;
  }

  sleep(1);

  const page = Math.floor(Math.random() * 2);
  const search = http.get(
    `${BASE_URL}/api/students/search?keyword=&page=${page}&size=10&sortBy=id&direction=asc`,
    { ...auth, tags: { name: 'GET /api/students/search' } },
  );
  searchTime.add(search.timings.duration);
  const searchOk = check(search, { 'search 200': (r) => r.status === 200 });
  appErrors.add(!searchOk);

  // Thời gian "suy nghĩ" của người dùng giữa hai thao tác
  sleep(1 + Math.random());
}

export function handleSummary(data) {
  const stamp = new Date().toISOString().replace(/[:.]/g, '-');
  const m = data.metrics;
  const v = (name, stat) => (m[name] && m[name].values[stat] !== undefined ? m[name].values[stat] : null);
  const fmt = (x) => (x === null ? '-' : x.toFixed(1));
  const lines = [
    `QLSV k6 - ${new Date().toISOString()} - ${BASE_URL} - ${VUS} VU trong ${DURATION}`,
    `Tong request: ${v('http_reqs', 'count')}, toc do trung binh: ${fmt(v('http_reqs', 'rate'))} req/s`,
    `Ty le loi: ${fmt((v('qlsv_errors', 'rate') || 0) * 100)} %`,
    `Thoi gian phan hoi (ms)        avg     p95     max`,
    `Tat ca request            ${fmt(v('http_req_duration', 'avg')).padStart(8)}${fmt(v('http_req_duration', 'p(95)')).padStart(8)}${fmt(v('http_req_duration', 'max')).padStart(8)}`,
    `POST /api/auth/login      ${fmt(v('qlsv_login_ms', 'avg')).padStart(8)}${fmt(v('qlsv_login_ms', 'p(95)')).padStart(8)}${fmt(v('qlsv_login_ms', 'max')).padStart(8)}`,
    `GET /api/students         ${fmt(v('qlsv_list_students_ms', 'avg')).padStart(8)}${fmt(v('qlsv_list_students_ms', 'p(95)')).padStart(8)}${fmt(v('qlsv_list_students_ms', 'max')).padStart(8)}`,
    `GET /api/students/search  ${fmt(v('qlsv_search_students_ms', 'avg')).padStart(8)}${fmt(v('qlsv_search_students_ms', 'p(95)')).padStart(8)}${fmt(v('qlsv_search_students_ms', 'max')).padStart(8)}`,
    '',
  ].join('\n');
  return {
    stdout: lines,
    [`results/summary-${VUS}vu-${stamp}.json`]: JSON.stringify(data, null, 2),
    [`results/summary-${VUS}vu-${stamp}.txt`]: lines,
  };
}
