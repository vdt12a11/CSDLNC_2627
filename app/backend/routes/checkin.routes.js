import { Router } from 'express';
import { requireRoles } from '../middleware/role.middleware.js';
import { runTimedQuery, sendError, sendSuccess } from '../utils/queryTimer.js';
import { handleSlicePing } from '../utils/stubHelper.js';

/**
 * [P3 - TÙNG-05] Nhánh: feat/tung-checkin
 * Phụ trách: Nguyễn Sơn Tùng (23120399) | Review chéo: Văn Đức Tuấn (23120397)
 * Kịch bản:
 *   - KB01 / VĐ1: Quét QR Check-in & Check-out (< 50ms)
 *   - KB02 / VĐ3: Lịch sử vào/ra theo khoảng ngày (Partition Elimination)
 *   - KB09 / VĐ3: Báo cáo Tỷ lệ lấp đầy phòng tập theo khung giờ (< 30ms)
 */
const router = Router();

const CHECKIN_ROLES = ['Role_HoiVien', 'Role_LeTan', 'Role_QuanLyCN', 'Role_GiamDoc'];
const REPORT_ROLES = ['Role_LeTan', 'Role_QuanLyCN', 'Role_GiamDoc'];

function normalizeDateTimeStr(input, fallback = '2026-12-16T18:00:00') {
  if (!input || typeof input !== 'string') return fallback;
  const trimmed = input.trim().replace(' ', 'T');
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(trimmed)) return `${trimmed}:00`;
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$/.test(trimmed)) return trimmed;
  return fallback;
}

function normalizeDateStr(input, fallback) {
  if (!input || typeof input !== 'string') return fallback;
  const trimmed = input.trim().slice(0, 10);
  return /^\d{4}-\d{2}-\d{2}$/.test(trimmed) ? trimmed : fallback;
}

function extractRuleCode(message = '', sqlNumber = null) {
  const match = String(message).match(/\[([A-Z0-9_/]+)\]/);
  if (match) return match[1];
  if (sqlNumber === 51106) return 'RB21';
  if (sqlNumber === 51102 || sqlNumber === 51107) return 'RB22';
  if (sqlNumber === 51103) return 'RB08';
  if (sqlNumber === 51104 || sqlNumber === 51105) return 'NSBR10';
  if (sqlNumber === 51101) return 'RB07';
  return 'RBTV';
}

// Giữ nguyên 2 endpoint ping cho khung kiểm tra phân quyền 403
router.get('/checkin/ping', requireRoles(...CHECKIN_ROLES), (req, res, next) =>
  handleSlicePing(req, res, next, {
    sliceName: 'Màn 1 — Quét QR Check-in / Check-out',
    owner: 'Nguyễn Sơn Tùng (feat/tung-checkin)',
    scenarios: ['KB01', 'VĐ1 (<50ms)', 'RB21', 'RB22'],
    tables: ['CHECK_IN', 'DANG_KY_GOI', 'CUA_KIEM_SOAT', 'LUOT_CHECK_IN_DANG_MO'],
    plannedEndpoints: ['POST /api/checkin/scan', 'POST /api/checkin/checkout'],
  })
);

router.get('/reports/occupancy/ping', requireRoles(...REPORT_ROLES), (req, res, next) =>
  handleSlicePing(req, res, next, {
    sliceName: 'Màn 2 — Lịch sử Check-in & Biểu đồ Lấp đầy',
    owner: 'Nguyễn Sơn Tùng (feat/tung-checkin)',
    scenarios: ['KB02', 'KB09', 'VĐ3 (Partition + Extract Table)'],
    tables: ['CHECK_IN', 'THONG_KE_LAP_DAY_KHUNG_GIO', 'CUA_KIEM_SOAT'],
    plannedEndpoints: ['GET /api/checkin/history', 'GET /api/reports/occupancy'],
  })
);

// ============================================================================
// 0. GET /api/checkin/context — Cửa kiểm soát, mẫu hội viên demo & lượt đang mở
// ============================================================================
router.get('/checkin/context', requireRoles(...CHECKIN_ROLES), async (req, res, next) => {
  try {
    const maCN = String(req.query.maCN || 'CN01').trim();
    const maHV = req.query.maHV ? String(req.query.maHV).trim() : null;
    const refTime = normalizeDateTimeStr(req.query.refTime, '2026-12-16T18:00:00');

    const timed = await runTimedQuery(req.dbMode, async (pool, sql, mode) => {
      const request = pool
        .request()
        .input('MaCN', sql.VarChar(20), maCN)
        .input('MaHV', sql.VarChar(20), maHV)
        .input('RefTimeStr', sql.VarChar(30), refTime);

      if (mode === 'new') {
        const result = await request.query(`
          DECLARE @Now DATETIME2(0) = COALESCE(TRY_CAST(@RefTimeStr AS DATETIME2(0)), SYSDATETIME());
          DECLARE @Ngay DATE = CAST(@Now AS DATE);

          -- RS0: Chi nhanh + Tong so dang tap
          SELECT
            cn.MaCN, cn.TenCN,
            CONVERT(VARCHAR(5), cn.GioMoCua, 108) AS GioMoCua,
            CONVERT(VARCHAR(5), cn.GioDongCua, 108) AS GioDongCua,
            cn.SucChuaToiDa, cn.TrangThai,
            (SELECT COUNT(*) FROM dbo.LUOT_CHECK_IN_DANG_MO WHERE MaCN = @MaCN) AS DangTapChiNhanh,
            (SELECT COUNT(*) FROM dbo.LUOT_CHECK_IN_DANG_MO) AS DangTapToanChuoi
          FROM dbo.CHI_NHANH cn
          WHERE cn.MaCN = @MaCN;

          -- RS1: Danh sach cua kiem soat cua chi nhanh
          SELECT MaCua, MaCN, TenCua, TrangThai
          FROM dbo.CUA_KIEM_SOAT
          WHERE MaCN = @MaCN
          ORDER BY MaCua;

          -- RS2: Danh sach hoi vien dang tap tai chi nhanh (bang nong ~20-30 dong, luot moi nhat len dau)
          SELECT TOP 50
            lm.MaCheckIn, lm.MaHV, hv.HoTen, hv.MaHang, hhv.TenHang,
            lm.MaCN, lm.MaCua, c.TenCua,
            CONVERT(VARCHAR(19), lm.ThoiGianVao, 126) AS ThoiGianVao,
            CASE WHEN @Now >= lm.ThoiGianVao THEN DATEDIFF(MINUTE, lm.ThoiGianVao, @Now) ELSE 0 END AS SoPhutDangTap
          FROM dbo.LUOT_CHECK_IN_DANG_MO lm
          JOIN dbo.HOI_VIEN hv      ON hv.MaHV = lm.MaHV
          JOIN dbo.HANG_HOI_VIEN hhv ON hhv.MaHang = hv.MaHang
          JOIN dbo.CUA_KIEM_SOAT c  ON c.MaCua = lm.MaCua
          WHERE lm.MaCN = @MaCN
          ORDER BY lm.MaCheckIn DESC;

          -- RS3: 3 Mau Preset that tu DB de test 1-click tren giao dien
          DECLARE @ValidHV VARCHAR(20), @ValidName NVARCHAR(100), @ValidGoi NVARCHAR(150);
          SELECT TOP 1
            @ValidHV = hv.MaHV, @ValidName = hv.HoTen, @ValidGoi = g.TenGoi
          FROM dbo.HOI_VIEN hv
          JOIN dbo.DANG_KY_GOI dk ON dk.MaHV = hv.MaHV
          JOIN dbo.GOI_DICH_VU g  ON g.MaGoi = dk.MaGoi
          JOIN dbo.DICH_VU_CHI_NHANH dvcn ON dvcn.MaCN = @MaCN AND dvcn.MaLoaiDV = dk.MaLoaiDV
          WHERE hv.TrangThai = N'Hoạt động'
            AND dk.TrangThai = N'Hoạt động'
            AND @Ngay BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
            AND dvcn.TuLuc <= @Now AND (dvcn.DenLuc IS NULL OR @Now < dvcn.DenLuc)
            AND NOT EXISTS (SELECT 1 FROM dbo.LUOT_CHECK_IN_DANG_MO lm WHERE lm.MaHV = hv.MaHV)
          ORDER BY hv.MaHV;

          DECLARE @ExpiredHV VARCHAR(20), @ExpiredName NVARCHAR(100), @ExpiredDate DATE;
          SELECT TOP 1
            @ExpiredHV = hv.MaHV, @ExpiredName = hv.HoTen, @ExpiredDate = x.MaxEnd
          FROM dbo.HOI_VIEN hv
          CROSS APPLY (
            SELECT MAX(dk.NgayKetThuc) AS MaxEnd
            FROM dbo.DANG_KY_GOI dk
            WHERE dk.MaHV = hv.MaHV
          ) x
          WHERE hv.TrangThai = N'Hoạt động'
            AND x.MaxEnd < @Ngay
            AND NOT EXISTS (
              SELECT 1 FROM dbo.DANG_KY_GOI dk2
              WHERE dk2.MaHV = hv.MaHV AND dk2.TrangThai = N'Hoạt động' AND @Ngay BETWEEN dk2.NgayBatDau AND dk2.NgayKetThuc
            )
            AND NOT EXISTS (SELECT 1 FROM dbo.LUOT_CHECK_IN_DANG_MO lm WHERE lm.MaHV = hv.MaHV)
          ORDER BY hv.MaHV;

          DECLARE @OpenHV VARCHAR(20), @OpenName NVARCHAR(100), @OpenGate VARCHAR(20);
          SELECT TOP 1
            @OpenHV = lm.MaHV, @OpenName = hv.HoTen, @OpenGate = lm.MaCua
          FROM dbo.LUOT_CHECK_IN_DANG_MO lm
          JOIN dbo.HOI_VIEN hv ON hv.MaHV = lm.MaHV
          ORDER BY CASE WHEN lm.MaCN = @MaCN THEN 0 ELSE 1 END, lm.ThoiGianVao DESC;

          SELECT
            @ValidHV AS ValidMaHV, @ValidName AS ValidHoTen, @ValidGoi AS ValidTenGoi,
            @ExpiredHV AS ExpiredMaHV, @ExpiredName AS ExpiredHoTen, CONVERT(VARCHAR(10), @ExpiredDate, 23) AS ExpiredNgayKT,
            @OpenHV AS OpenMaHV, @OpenName AS OpenHoTen, @OpenGate AS OpenMaCua;

          -- RS4: Thong tin the hoi vien (cho cong /user/checkin)
          IF @MaHV IS NOT NULL
          BEGIN
            SELECT TOP 1
              hv.MaHV, hv.HoTen, hv.SDT, hv.TrangThai, hv.DiemLoyalty, hv.MaHang, hhv.TenHang,
              pkg.MaDK, pkg.TenGoi, CONVERT(VARCHAR(10), pkg.NgayBatDau, 23) AS NgayBatDau,
              CONVERT(VARCHAR(10), pkg.NgayKetThuc, 23) AS NgayKetThuc, pkg.TrangThaiGoi,
              op.MaCheckIn AS OpenMaCheckIn, op.MaCN AS OpenMaCN, op.MaCua AS OpenMaCua,
              CONVERT(VARCHAR(19), op.ThoiGianVao, 126) AS OpenThoiGianVao
            FROM dbo.HOI_VIEN hv
            JOIN dbo.HANG_HOI_VIEN hhv ON hhv.MaHang = hv.MaHang
            OUTER APPLY (
              SELECT TOP 1
                dk.MaDK, g.TenGoi, dk.NgayBatDau, dk.NgayKetThuc,
                CASE
                  WHEN dk.TrangThai = N'Hoạt động' AND @Ngay BETWEEN dk.NgayBatDau AND dk.NgayKetThuc THEN N'Còn hiệu lực'
                  WHEN dk.NgayKetThuc < @Ngay THEN N'Đã hết hạn'
                  ELSE dk.TrangThai
                END AS TrangThaiGoi
              FROM dbo.DANG_KY_GOI dk
              JOIN dbo.GOI_DICH_VU g ON g.MaGoi = dk.MaGoi
              WHERE dk.MaHV = hv.MaHV
              ORDER BY CASE WHEN dk.TrangThai = N'Hoạt động' AND @Ngay BETWEEN dk.NgayBatDau AND dk.NgayKetThuc THEN 0 ELSE 1 END,
                       dk.NgayKetThuc DESC
            ) pkg
            OUTER APPLY (
              SELECT TOP 1 lm.MaCheckIn, lm.MaCN, lm.MaCua, lm.ThoiGianVao
              FROM dbo.LUOT_CHECK_IN_DANG_MO lm
              WHERE lm.MaHV = hv.MaHV
            ) op
            WHERE hv.MaHV = @MaHV;
          END
        `);

        return {
          branch: result.recordsets[0]?.[0] || null,
          gates: result.recordsets[1] || [],
          activeSessions: result.recordsets[2] || [],
          presets: result.recordsets[3]?.[0] || null,
          memberProfile: result.recordsets[4]?.[0] || null,
        };
      }

      // mode === 'old' (FitLifeHub_BCNF_Old: khong co LUOT_CHECK_IN_DANG_MO, DANG_KY_GOI khong co MaHV)
      const result = await request.query(`
        DECLARE @Now DATETIME2(0) = COALESCE(TRY_CAST(@RefTimeStr AS DATETIME2(0)), SYSDATETIME());
        DECLARE @Ngay DATE = CAST(@Now AS DATE);

        SELECT
          cn.MaCN, cn.TenCN,
          CONVERT(VARCHAR(5), cn.GioMoCua, 108) AS GioMoCua,
          CONVERT(VARCHAR(5), cn.GioDongCua, 108) AS GioDongCua,
          cn.SucChuaToiDa, cn.TrangThai,
          (SELECT COUNT(*) FROM dbo.CHECK_IN ci JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua WHERE c.MaCN = @MaCN AND ci.ThoiGianRa IS NULL) AS DangTapChiNhanh,
          (SELECT COUNT(*) FROM dbo.CHECK_IN ci WHERE ci.ThoiGianRa IS NULL) AS DangTapToanChuoi
        FROM dbo.CHI_NHANH cn
        WHERE cn.MaCN = @MaCN;

        SELECT MaCua, MaCN, TenCua, TrangThai
        FROM dbo.CUA_KIEM_SOAT
        WHERE MaCN = @MaCN
        ORDER BY MaCua;

        SELECT TOP 50
          ci.MaCheckIn, ci.MaHV, hv.HoTen, hv.MaHang, hhv.TenHang,
          c.MaCN, ci.MaCua, c.TenCua,
          CONVERT(VARCHAR(19), ci.ThoiGianVao, 126) AS ThoiGianVao,
          CASE WHEN @Now >= ci.ThoiGianVao THEN DATEDIFF(MINUTE, ci.ThoiGianVao, @Now) ELSE 0 END AS SoPhutDangTap
        FROM dbo.CHECK_IN ci
        JOIN dbo.CUA_KIEM_SOAT c   ON c.MaCua = ci.MaCua
        JOIN dbo.HOI_VIEN hv       ON hv.MaHV = ci.MaHV
        JOIN dbo.HANG_HOI_VIEN hhv ON hhv.MaHang = hv.MaHang
        WHERE c.MaCN = @MaCN AND ci.ThoiGianRa IS NULL
        ORDER BY ci.MaCheckIn DESC;

        DECLARE @ValidHV VARCHAR(20), @ValidName NVARCHAR(100), @ValidGoi NVARCHAR(150);
        SELECT TOP 1
          @ValidHV = hv.MaHV, @ValidName = hv.HoTen, @ValidGoi = g.TenGoi
        FROM dbo.HOI_VIEN hv
        JOIN dbo.HOA_DON hd       ON hd.MaHV = hv.MaHV
        JOIN dbo.CT_HOA_DON cthd  ON cthd.MaHD = hd.MaHD
        JOIN dbo.DANG_KY_GOI dk   ON dk.MaHD = cthd.MaHD AND dk.MaCTHD = cthd.MaCTHD
        JOIN dbo.GOI_DICH_VU g    ON g.MaGoi = cthd.MaGoi
        JOIN dbo.DICH_VU_CHI_NHANH dvcn ON dvcn.MaCN = @MaCN AND dvcn.MaLoaiDV = g.MaLoaiDV
        WHERE hv.TrangThai = N'Hoạt động'
          AND dk.TrangThai = N'Hoạt động'
          AND @Ngay BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
          AND dvcn.TuLuc <= @Now AND (dvcn.DenLuc IS NULL OR @Now < dvcn.DenLuc)
          AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN ci WHERE ci.MaHV = hv.MaHV AND ci.ThoiGianRa IS NULL);

        DECLARE @ExpiredHV VARCHAR(20), @ExpiredName NVARCHAR(100), @ExpiredDate DATE;
        SELECT TOP 1
          @ExpiredHV = hv.MaHV, @ExpiredName = hv.HoTen, @ExpiredDate = dk.NgayKetThuc
        FROM dbo.DANG_KY_GOI dk
        JOIN dbo.CT_HOA_DON cthd ON cthd.MaHD = dk.MaHD AND cthd.MaCTHD = dk.MaCTHD
        JOIN dbo.HOA_DON hd      ON hd.MaHD = cthd.MaHD
        JOIN dbo.HOI_VIEN hv     ON hv.MaHV = hd.MaHV
        WHERE hv.TrangThai = N'Hoạt động'
          AND dk.NgayKetThuc < @Ngay
          AND NOT EXISTS (
            SELECT 1 FROM dbo.HOA_DON hd2
            JOIN dbo.CT_HOA_DON ct2 ON ct2.MaHD = hd2.MaHD
            JOIN dbo.DANG_KY_GOI dk2 ON dk2.MaHD = ct2.MaHD AND dk2.MaCTHD = ct2.MaCTHD
            WHERE hd2.MaHV = hv.MaHV AND dk2.TrangThai = N'Hoạt động' AND @Ngay BETWEEN dk2.NgayBatDau AND dk2.NgayKetThuc
          )
          AND NOT EXISTS (SELECT 1 FROM dbo.CHECK_IN ci WHERE ci.MaHV = hv.MaHV AND ci.ThoiGianRa IS NULL);

        DECLARE @OpenHV VARCHAR(20), @OpenName NVARCHAR(100), @OpenGate VARCHAR(20);
        SELECT TOP 1
          @OpenHV = ci.MaHV, @OpenName = hv.HoTen, @OpenGate = ci.MaCua
        FROM dbo.CHECK_IN ci
        JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
        JOIN dbo.HOI_VIEN hv     ON hv.MaHV = ci.MaHV
        WHERE ci.ThoiGianRa IS NULL
        ORDER BY CASE WHEN c.MaCN = @MaCN THEN 0 ELSE 1 END, ci.ThoiGianVao DESC;

        SELECT
          @ValidHV AS ValidMaHV, @ValidName AS ValidHoTen, @ValidGoi AS ValidTenGoi,
          @ExpiredHV AS ExpiredMaHV, @ExpiredName AS ExpiredHoTen, CONVERT(VARCHAR(10), @ExpiredDate, 23) AS ExpiredNgayKT,
          @OpenHV AS OpenMaHV, @OpenName AS OpenHoTen, @OpenGate AS OpenMaCua;

        IF @MaHV IS NOT NULL
        BEGIN
          SELECT TOP 1
            hv.MaHV, hv.HoTen, hv.SDT, hv.TrangThai, hv.DiemLoyalty, hv.MaHang, hhv.TenHang,
            pkg.MaDK, pkg.TenGoi, CONVERT(VARCHAR(10), pkg.NgayBatDau, 23) AS NgayBatDau,
            CONVERT(VARCHAR(10), pkg.NgayKetThuc, 23) AS NgayKetThuc, pkg.TrangThaiGoi,
            op.MaCheckIn AS OpenMaCheckIn, op.MaCN AS OpenMaCN, op.MaCua AS OpenMaCua,
            CONVERT(VARCHAR(19), op.ThoiGianVao, 126) AS OpenThoiGianVao
          FROM dbo.HOI_VIEN hv
          JOIN dbo.HANG_HOI_VIEN hhv ON hhv.MaHang = hv.MaHang
          OUTER APPLY (
            SELECT TOP 1
              dk.MaDK, g.TenGoi, dk.NgayBatDau, dk.NgayKetThuc,
              CASE
                WHEN dk.TrangThai = N'Hoạt động' AND @Ngay BETWEEN dk.NgayBatDau AND dk.NgayKetThuc THEN N'Còn hiệu lực'
                WHEN dk.NgayKetThuc < @Ngay THEN N'Đã hết hạn'
                ELSE dk.TrangThai
              END AS TrangThaiGoi
            FROM dbo.HOA_DON hd
            JOIN dbo.CT_HOA_DON cthd ON cthd.MaHD = hd.MaHD
            JOIN dbo.DANG_KY_GOI dk  ON dk.MaHD = cthd.MaHD AND dk.MaCTHD = cthd.MaCTHD
            JOIN dbo.GOI_DICH_VU g   ON g.MaGoi = cthd.MaGoi
            WHERE hd.MaHV = hv.MaHV
            ORDER BY CASE WHEN dk.TrangThai = N'Hoạt động' AND @Ngay BETWEEN dk.NgayBatDau AND dk.NgayKetThuc THEN 0 ELSE 1 END,
                     dk.NgayKetThuc DESC
          ) pkg
          OUTER APPLY (
            SELECT TOP 1 ci.MaCheckIn, c.MaCN, ci.MaCua, ci.ThoiGianVao
            FROM dbo.CHECK_IN ci
            JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
            WHERE ci.MaHV = hv.MaHV AND ci.ThoiGianRa IS NULL
          ) op
          WHERE hv.MaHV = @MaHV;
        END
      `);

      return {
        branch: result.recordsets[0]?.[0] || null,
        gates: result.recordsets[1] || [],
        activeSessions: result.recordsets[2] || [],
        presets: result.recordsets[3]?.[0] || null,
        memberProfile: result.recordsets[4]?.[0] || null,
      };
    });

    return sendSuccess(res, {
      data: timed.data,
      message: 'Đã tải ngữ cảnh cổng kiểm soát Check-in.',
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// Helper thực thi Quét QR trên 1 Pool (hỗ trợ cả ghi thật lẫn dryRun ROLLBACK)
// ============================================================================
async function executeScanOnPool(pool, sql, mode, { maHV, maCN, maCua, thoiGianVao, dryRun = false }) {
  const req = pool
    .request()
    .input('MaHV', sql.VarChar(20), maHV)
    .input('MaCN', sql.VarChar(20), maCN)
    .input('MaCua', sql.VarChar(20), maCua)
    .input('ThoiGianStr', sql.VarChar(30), thoiGianVao)
    .input('DryRun', sql.Bit, dryRun ? 1 : 0);

  if (mode === 'new') {
    const rs = await req.query(`
      SET NOCOUNT ON;
      DECLARE @Now DATETIME2(0) = COALESCE(TRY_CAST(@ThoiGianStr AS DATETIME2(0)), SYSDATETIME());
      DECLARE @Ngay DATE = CAST(@Now AS DATE);
      DECLARE @IdMoi BIGINT = NULL;
      DECLARE @Allowed BIT = 0;
      DECLARE @ErrNum INT = NULL;
      DECLARE @ErrMsg NVARCHAR(400) = NULL;
      DECLARE @MaxId BIGINT = NULL;

      IF @DryRun = 1
      BEGIN
        BEGIN TRAN;
      END

      BEGIN TRY
        EXEC dbo.usp_CheckIn_QuetThe
          @MaHV = @MaHV,
          @MaCN = @MaCN,
          @MaCua = @MaCua,
          @ThoiGianVao = @Now,
          @MaCheckInMoi = @IdMoi OUTPUT;
        SET @Allowed = 1;
      END TRY
      BEGIN CATCH
        SET @Allowed = 0;
        SET @ErrNum = ERROR_NUMBER();
        SET @ErrMsg = ERROR_MESSAGE();
      END CATCH

      IF @DryRun = 1 AND @@TRANCOUNT > 0
        ROLLBACK TRAN;

      SELECT
        @Allowed AS Allowed,
        @IdMoi AS MaCheckIn,
        @ErrNum AS SqlErrorNumber,
        @ErrMsg AS ErrorMessage,
        CONVERT(VARCHAR(19), @Now, 126) AS ThoiGianVao,
        hv.MaHV,
        hv.HoTen,
        hv.TrangThai AS TrangThaiHV,
        hv.MaHang,
        hhv.TenHang,
        c.MaCua,
        c.TenCua,
        cn.MaCN,
        cn.TenCN,
        pkg.MaDK,
        pkg.TenGoi,
        pkg.TenLoaiDV,
        CONVERT(VARCHAR(10), pkg.NgayBatDau, 23) AS NgayBatDau,
        CONVERT(VARCHAR(10), pkg.NgayKetThuc, 23) AS NgayKetThuc,
        pkg.TrangThai AS TrangThaiGoi,
        op.MaCheckIn AS OpenMaCheckIn,
        op.MaCN AS OpenMaCN,
        op.MaCua AS OpenMaCua,
        CONVERT(VARCHAR(19), op.ThoiGianVao, 126) AS OpenThoiGianVao
      FROM (SELECT 1 AS dummy) d
      LEFT JOIN dbo.HOI_VIEN hv       ON hv.MaHV = @MaHV
      LEFT JOIN dbo.HANG_HOI_VIEN hhv ON hhv.MaHang = hv.MaHang
      LEFT JOIN dbo.CUA_KIEM_SOAT c   ON c.MaCua = @MaCua
      LEFT JOIN dbo.CHI_NHANH cn      ON cn.MaCN = @MaCN
      OUTER APPLY (
        SELECT TOP 1
          dk.MaDK, g.TenGoi, ldv.TenLoaiDV, dk.NgayBatDau, dk.NgayKetThuc, dk.TrangThai
        FROM dbo.DANG_KY_GOI dk
        JOIN dbo.GOI_DICH_VU g    ON g.MaGoi = dk.MaGoi
        JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dk.MaLoaiDV
        WHERE dk.MaHV = @MaHV
          AND dk.TrangThai = N'Hoạt động'
        ORDER BY dk.NgayKetThuc DESC
      ) pkg
      OUTER APPLY (
        SELECT TOP 1 lm.MaCheckIn, lm.MaCN, lm.MaCua, lm.ThoiGianVao
        FROM dbo.LUOT_CHECK_IN_DANG_MO lm
        WHERE lm.MaHV = @MaHV
      ) op;
    `);
    return rs.recordset[0];
  }

  // mode === 'old' (FitLifeHub_BCNF_Old: JOIN 6 bang + quet CHECK_IN 570k dong)
  const rs = await req.query(`
    SET NOCOUNT ON;
    DECLARE @Now DATETIME2(0) = COALESCE(TRY_CAST(@ThoiGianStr AS DATETIME2(0)), SYSDATETIME());
    DECLARE @Ngay DATE = CAST(@Now AS DATE);
    DECLARE @Gio TIME(0) = CAST(@Now AS TIME(0));
    DECLARE @IdMoi BIGINT = NULL;
    DECLARE @Allowed BIT = 0;
    DECLARE @ErrNum INT = NULL;
    DECLARE @ErrMsg NVARCHAR(400) = NULL;
    DECLARE @MaxId BIGINT = NULL;

    IF @DryRun = 1
    BEGIN
      BEGIN TRAN;
    END

    DECLARE @HV_Status NVARCHAR(20), @Cua_Status NVARCHAR(30), @CN_Status NVARCHAR(30);
    DECLARE @GioMo TIME(0), @GioDong TIME(0), @ValidMaDK VARCHAR(20);

    SELECT @HV_Status = TrangThai FROM dbo.HOI_VIEN WHERE MaHV = @MaHV;
    SELECT @Cua_Status = TrangThai FROM dbo.CUA_KIEM_SOAT WHERE MaCua = @MaCua AND MaCN = @MaCN;
    SELECT @CN_Status = TrangThai, @GioMo = GioMoCua, @GioDong = GioDongCua FROM dbo.CHI_NHANH WHERE MaCN = @MaCN;

    IF @HV_Status IS NULL
    BEGIN
      SET @ErrNum = 51101;
      SET @ErrMsg = N'[RB07] Hội viên không tồn tại trong hệ thống.';
    END
    ELSE IF @HV_Status <> N'Hoạt động'
    BEGIN
      SET @ErrNum = 51102;
      SET @ErrMsg = N'[RB22] Hội viên không ở trạng thái Hoạt động, không thể Check-in.';
    END
    ELSE IF @Cua_Status IS NULL
    BEGIN
      SET @ErrNum = 51103;
      SET @ErrMsg = N'[RB08] Cửa kiểm soát không tồn tại hoặc không thuộc chi nhánh này.';
    END
    ELSE IF @Cua_Status <> N'Hoạt động'
    BEGIN
      SET @ErrNum = 51104;
      SET @ErrMsg = N'[NSBR10] Cửa kiểm soát hiện không hoạt động.';
    END
    ELSE IF @CN_Status <> N'Hoạt động' OR @Gio < @GioMo OR @Gio > @GioDong
    BEGIN
      SET @ErrNum = 51105;
      SET @ErrMsg = N'[NSBR10] Chi nhánh không hoạt động hoặc ngoài giờ mở cửa.';
    END
    ELSE IF EXISTS (SELECT 1 FROM dbo.CHECK_IN ci WHERE ci.MaHV = @MaHV AND ci.ThoiGianRa IS NULL)
    BEGIN
      SET @ErrNum = 51106;
      SET @ErrMsg = N'[RB21] Hội viên đang có lượt Check-in chưa đóng (chưa Check-out).';
    END
    ELSE
    BEGIN
      SELECT TOP 1 @ValidMaDK = dk.MaDK
      FROM dbo.HOI_VIEN hv
      JOIN dbo.HOA_DON hd             ON hd.MaHV = hv.MaHV
      JOIN dbo.CT_HOA_DON cthd        ON cthd.MaHD = hd.MaHD
      JOIN dbo.DANG_KY_GOI dk         ON dk.MaHD = cthd.MaHD AND dk.MaCTHD = cthd.MaCTHD
      JOIN dbo.GOI_DICH_VU g          ON g.MaGoi = cthd.MaGoi
      JOIN dbo.DICH_VU_CHI_NHANH dvcn ON dvcn.MaCN = @MaCN AND dvcn.MaLoaiDV = g.MaLoaiDV
      WHERE hv.MaHV = @MaHV
        AND dk.TrangThai = N'Hoạt động'
        AND @Ngay BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
        AND dvcn.TuLuc <= @Now AND (dvcn.DenLuc IS NULL OR @Now < dvcn.DenLuc);

      IF @ValidMaDK IS NULL
      BEGIN
        SET @ErrNum = 51107;
        SET @ErrMsg = N'[RB22] Hội viên không có gói hợp lệ hoặc chi nhánh không cung cấp dịch vụ.';
      END
      ELSE
      BEGIN
        INSERT INTO dbo.CHECK_IN (MaHV, MaCua, ThoiGianVao, ThoiGianRa)
        VALUES (@MaHV, @MaCua, @Now, NULL);
        SET @IdMoi = SCOPE_IDENTITY();
        SET @Allowed = 1;
      END
    END

    IF @DryRun = 1 AND @@TRANCOUNT > 0
      ROLLBACK TRAN;

    SELECT
      @Allowed AS Allowed,
      @IdMoi AS MaCheckIn,
      @ErrNum AS SqlErrorNumber,
      @ErrMsg AS ErrorMessage,
      CONVERT(VARCHAR(19), @Now, 126) AS ThoiGianVao,
      hv.MaHV,
      hv.HoTen,
      hv.TrangThai AS TrangThaiHV,
      hv.MaHang,
      hhv.TenHang,
      c.MaCua,
      c.TenCua,
      cn.MaCN,
      cn.TenCN,
      pkg.MaDK,
      pkg.TenGoi,
      pkg.TenLoaiDV,
      CONVERT(VARCHAR(10), pkg.NgayBatDau, 23) AS NgayBatDau,
      CONVERT(VARCHAR(10), pkg.NgayKetThuc, 23) AS NgayKetThuc,
      pkg.TrangThai AS TrangThaiGoi
    FROM (SELECT 1 AS dummy) d
    LEFT JOIN dbo.HOI_VIEN hv       ON hv.MaHV = @MaHV
    LEFT JOIN dbo.HANG_HOI_VIEN hhv ON hhv.MaHang = hv.MaHang
    LEFT JOIN dbo.CUA_KIEM_SOAT c   ON c.MaCua = @MaCua
    LEFT JOIN dbo.CHI_NHANH cn      ON cn.MaCN = @MaCN
    OUTER APPLY (
      SELECT TOP 1
        dk.MaDK, g.TenGoi, ldv.TenLoaiDV, dk.NgayBatDau, dk.NgayKetThuc, dk.TrangThai
      FROM dbo.HOA_DON hd
      JOIN dbo.CT_HOA_DON cthd  ON cthd.MaHD = hd.MaHD
      JOIN dbo.DANG_KY_GOI dk   ON dk.MaHD = cthd.MaHD AND dk.MaCTHD = cthd.MaCTHD
      JOIN dbo.GOI_DICH_VU g    ON g.MaGoi = cthd.MaGoi
      JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = g.MaLoaiDV
      WHERE hd.MaHV = @MaHV
      ORDER BY CASE WHEN dk.MaDK = @ValidMaDK THEN 0 ELSE 1 END, dk.NgayKetThuc DESC
    ) pkg;
  `);
  return rs.recordset[0];
}

function formatScanPayload(row) {
  const allowed = Boolean(row?.Allowed);
  const ruleCode = allowed ? 'OK' : extractRuleCode(row?.ErrorMessage, row?.SqlErrorNumber);
  return {
    allowed,
    ruleCode,
    maCheckIn: row?.MaCheckIn ? Number(row.MaCheckIn) : null,
    thoiGianVao: row?.ThoiGianVao || null,
    reason: allowed
      ? `Chào mừng ${row?.HoTen || row?.MaHV}! Đã mở cổng ${row?.TenCua || row?.MaCua}.`
      : row?.ErrorMessage || 'Từ chối mở cổng kiểm soát.',
    member: row?.MaHV
      ? {
          maHV: row.MaHV,
          hoTen: row.HoTen,
          trangThai: row.TrangThaiHV,
          maHang: row.MaHang,
          tenHang: row.TenHang,
        }
      : null,
    packageInfo: row?.MaDK
      ? {
          maDK: row.MaDK,
          tenGoi: row.TenGoi,
          tenLoaiDV: row.TenLoaiDV,
          ngayBatDau: row.NgayBatDau,
          ngayKetThuc: row.NgayKetThuc,
          trangThai: row.TrangThaiGoi,
        }
      : null,
    gate: {
      maCN: row?.MaCN || null,
      tenCN: row?.TenCN || null,
      maCua: row?.MaCua || null,
      tenCua: row?.TenCua || null,
    },
    openSession: row?.OpenMaCheckIn
      ? {
          maCheckIn: Number(row.OpenMaCheckIn),
          maCN: row.OpenMaCN,
          maCua: row.OpenMaCua,
          thoiGianVao: row.OpenThoiGianVao,
        }
      : null,
  };
}

// ============================================================================
// 1. POST /api/checkin/scan — Quét QR Check-in (Ghi thật trên DB đang chọn)
// ============================================================================
router.post('/checkin/scan', requireRoles(...CHECKIN_ROLES), async (req, res, next) => {
  try {
    const maHV = String(req.body?.maHV || '').trim().toUpperCase();
    const maCN = String(req.body?.maCN || 'CN01').trim().toUpperCase();
    const maCua = String(req.body?.maCua || 'CUA001').trim().toUpperCase();
    const thoiGianVao = normalizeDateTimeStr(req.body?.thoiGianVao, '2026-12-16T18:00:00');

    if (!maHV || !maCN || !maCua) {
      return sendError(res, {
        status: 400,
        dbMode: req.dbMode,
        executionTimeMs: 0,
        message: 'Vui lòng nhập đủ Mã hội viên, Chi nhánh và Cửa kiểm soát.',
      });
    }

    const timed = await runTimedQuery(req.dbMode, (pool, sql, mode) =>
      executeScanOnPool(pool, sql, mode, { maHV, maCN, maCua, thoiGianVao, dryRun: false })
    );

    const payload = formatScanPayload(timed.data);
    if (!payload.allowed) {
      return sendError(res, {
        status: 409,
        dbMode: timed.dbMode,
        executionTimeMs: timed.executionTimeMs,
        message: payload.reason,
        data: payload,
      });
    }

    return sendSuccess(res, {
      status: 200,
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
      message: payload.reason,
      data: payload,
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// 1b. POST /api/checkin/compare — Đo đối chiếu 1-click BCNF Gốc vs Vật lý Mới
//     (Chạy trong ROLLBACK sạch 100% trên cả 2 DB để so sánh ms trực tiếp)
// ============================================================================
router.post('/checkin/compare', requireRoles(...CHECKIN_ROLES), async (req, res, next) => {
  try {
    const maHV = String(req.body?.maHV || '').trim().toUpperCase();
    const maCN = String(req.body?.maCN || 'CN01').trim().toUpperCase();
    const maCua = String(req.body?.maCua || 'CUA001').trim().toUpperCase();
    const thoiGianVao = normalizeDateTimeStr(req.body?.thoiGianVao, '2026-12-16T18:00:00');

    if (!maHV || !maCN || !maCua) {
      return sendError(res, {
        status: 400,
        dbMode: req.dbMode,
        executionTimeMs: 0,
        message: 'Thiếu thông tin hội viên hoặc cửa kiểm soát để đo so sánh.',
      });
    }

    const oldTimed = await runTimedQuery('old', (pool, sql) =>
      executeScanOnPool(pool, sql, 'old', { maHV, maCN, maCua, thoiGianVao, dryRun: true })
    );
    const newTimed = await runTimedQuery('new', (pool, sql) =>
      executeScanOnPool(pool, sql, 'new', { maHV, maCN, maCua, thoiGianVao, dryRun: true })
    );

    const speedup =
      newTimed.executionTimeMs > 0
        ? Number((oldTimed.executionTimeMs / newTimed.executionTimeMs).toFixed(1))
        : null;
    const savedPct =
      oldTimed.executionTimeMs > 0
        ? Number((((oldTimed.executionTimeMs - newTimed.executionTimeMs) / oldTimed.executionTimeMs) * 100).toFixed(1))
        : 0;

    const currentTimed = req.dbMode === 'old' ? oldTimed : newTimed;
    return sendSuccess(res, {
      dbMode: req.dbMode,
      executionTimeMs: currentTimed.executionTimeMs,
      message: `Đo đối chiếu xong: BCNF Gốc ${oldTimed.executionTimeMs} ms → Vật lý Mới ${newTimed.executionTimeMs} ms.`,
      data: {
        oldMs: oldTimed.executionTimeMs,
        newMs: newTimed.executionTimeMs,
        speedup,
        savedPct,
        previewResult: formatScanPayload(newTimed.data),
      },
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// 2. POST /api/checkin/checkout — Đóng lượt Check-in đang mở
// ============================================================================
router.post('/checkin/checkout', requireRoles(...CHECKIN_ROLES), async (req, res, next) => {
  try {
    const maHV = String(req.body?.maHV || '').trim().toUpperCase();
    const explicitRa = req.body?.thoiGianRa ? normalizeDateTimeStr(req.body.thoiGianRa, null) : null;

    if (!maHV) {
      return sendError(res, {
        status: 400,
        dbMode: req.dbMode,
        executionTimeMs: 0,
        message: 'Thiếu Mã hội viên cần Check-out.',
      });
    }

    const timed = await runTimedQuery(req.dbMode, async (pool, sql, mode) => {
      const r = pool
        .request()
        .input('MaHV', sql.VarChar(20), maHV)
        .input('ThoiGianRaStr', sql.VarChar(30), explicitRa);

      if (mode === 'new') {
        const rs = await r.query(`
          SET NOCOUNT ON;
          DECLARE @Vao DATETIME2(0), @MaCN VARCHAR(20), @MaCua VARCHAR(20);
          SELECT @Vao = ThoiGianVao, @MaCN = MaCN, @MaCua = MaCua
          FROM dbo.LUOT_CHECK_IN_DANG_MO
          WHERE MaHV = @MaHV;

          IF @Vao IS NULL
            THROW 51111, N'[RB21] Hội viên không có lượt Check-in nào đang mở để Check-out.', 1;

          DECLARE @Ra DATETIME2(0) = COALESCE(TRY_CAST(@ThoiGianRaStr AS DATETIME2(0)), DATEADD(MINUTE, 60, @Vao));
          IF @Ra < @Vao SET @Ra = DATEADD(MINUTE, 45, @Vao);

          DECLARE @IdDong BIGINT;
          EXEC dbo.usp_CheckOut
            @MaHV = @MaHV,
            @ThoiGianRa = @Ra,
            @MaCheckInDaDong = @IdDong OUTPUT;

          SELECT
            @IdDong AS MaCheckIn,
            @MaHV AS MaHV,
            hv.HoTen,
            @MaCN AS MaCN,
            @MaCua AS MaCua,
            CONVERT(VARCHAR(19), @Vao, 126) AS ThoiGianVao,
            CONVERT(VARCHAR(19), @Ra, 126) AS ThoiGianRa,
            DATEDIFF(MINUTE, @Vao, @Ra) AS ThoiLuongPhut
          FROM dbo.HOI_VIEN hv
          WHERE hv.MaHV = @MaHV;
        `);
        return rs.recordset[0];
      }

      // mode === 'old' (quet CHECK_IN 570k dong tim luot mo)
      const rs = await r.query(`
        SET NOCOUNT ON;
        DECLARE @MaCheckIn BIGINT, @Vao DATETIME2(0), @MaCua VARCHAR(20), @MaCN VARCHAR(20);
        SELECT TOP 1
          @MaCheckIn = ci.MaCheckIn, @Vao = ci.ThoiGianVao, @MaCua = ci.MaCua, @MaCN = c.MaCN
        FROM dbo.CHECK_IN ci
        JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
        WHERE ci.MaHV = @MaHV AND ci.ThoiGianRa IS NULL
        ORDER BY ci.ThoiGianVao DESC;

        IF @MaCheckIn IS NULL
          THROW 51111, N'[RB21] Hội viên không có lượt Check-in nào đang mở để Check-out.', 1;

        DECLARE @Ra DATETIME2(0) = COALESCE(TRY_CAST(@ThoiGianRaStr AS DATETIME2(0)), DATEADD(MINUTE, 60, @Vao));
        IF @Ra < @Vao SET @Ra = DATEADD(MINUTE, 45, @Vao);

        UPDATE dbo.CHECK_IN
        SET ThoiGianRa = @Ra
        WHERE MaCheckIn = @MaCheckIn;

        SELECT
          @MaCheckIn AS MaCheckIn,
          @MaHV AS MaHV,
          hv.HoTen,
          @MaCN AS MaCN,
          @MaCua AS MaCua,
          CONVERT(VARCHAR(19), @Vao, 126) AS ThoiGianVao,
          CONVERT(VARCHAR(19), @Ra, 126) AS ThoiGianRa,
          DATEDIFF(MINUTE, @Vao, @Ra) AS ThoiLuongPhut
        FROM dbo.HOI_VIEN hv
        WHERE hv.MaHV = @MaHV;
      `);
      return rs.recordset[0];
    });

    return sendSuccess(res, {
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
      message: `Đã Check-out thành công cho ${timed.data?.HoTen || maHV} (#${timed.data?.MaCheckIn}).`,
      data: timed.data,
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// 3. GET /api/checkin/history — Lịch sử vào/ra & Chứng minh Partition Elimination
// ============================================================================
async function queryHistoryOnPool(pool, sql, mode, { maCN, maHV, tuNgay, denNgay, onlyOpen, limit }) {
  const r = pool
    .request()
    .input('MaCN', sql.VarChar(20), maCN && maCN !== 'ALL' ? maCN : null)
    .input('MaHV', sql.VarChar(40), maHV || null)
    .input('TuNgayStr', sql.VarChar(10), tuNgay)
    .input('DenNgayStr', sql.VarChar(10), denNgay)
    .input('OnlyOpen', sql.Bit, onlyOpen ? 1 : 0)
    .input('TopN', sql.Int, limit);

  if (mode === 'new') {
    const rs = await r.query(`
      SET NOCOUNT ON;
      DECLARE @TuLuc DATETIME2(0) = CAST(COALESCE(TRY_CAST(@TuNgayStr AS DATE), '2026-12-10') AS DATETIME2(0));
      DECLARE @DenLucExclusive DATETIME2(0) = DATEADD(DAY, 1, CAST(COALESCE(TRY_CAST(@DenNgayStr AS DATE), '2026-12-16') AS DATETIME2(0)));

      -- RS0: Danh sach lich su check-in (kich hoat Partition Elimination theo ThoiGianVao)
      SELECT TOP (@TopN)
        ci.MaCheckIn,
        ci.MaHV,
        hv.HoTen,
        hv.MaHang,
        ci.MaCN,
        cn.TenCN,
        ci.MaCua,
        c.TenCua,
        CONVERT(VARCHAR(19), ci.ThoiGianVao, 126) AS ThoiGianVao,
        CASE WHEN ci.ThoiGianRa IS NOT NULL THEN CONVERT(VARCHAR(19), ci.ThoiGianRa, 126) ELSE NULL END AS ThoiGianRa,
        CASE WHEN ci.ThoiGianRa IS NOT NULL THEN DATEDIFF(MINUTE, ci.ThoiGianVao, ci.ThoiGianRa) ELSE NULL END AS ThoiLuongPhut,
        $PARTITION.pf_CheckIn_Quarterly(ci.ThoiGianVao) AS PartitionNo
      FROM dbo.CHECK_IN ci
      JOIN dbo.HOI_VIEN hv     ON hv.MaHV = ci.MaHV
      JOIN dbo.CHI_NHANH cn    ON cn.MaCN = ci.MaCN
      JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
      WHERE ci.ThoiGianVao >= @TuLuc
        AND ci.ThoiGianVao <  @DenLucExclusive
        AND (@MaCN IS NULL OR ci.MaCN = @MaCN)
        AND (@MaHV IS NULL OR ci.MaHV = @MaHV OR hv.HoTen LIKE N'%' + @MaHV + N'%')
        AND (@OnlyOpen = 0 OR ci.ThoiGianRa IS NULL)
      ORDER BY ci.ThoiGianVao DESC;

      -- RS1: Thong ke nhanh trong khoang loc (< 1ms nho bang rut trich + bang nong)
      DECLARE @TuNgayD DATE = COALESCE(TRY_CAST(@TuNgayStr AS DATE), '2026-12-10');
      DECLARE @DenNgayD DATE = COALESCE(TRY_CAST(@DenNgayStr AS DATE), '2026-12-16');
      DECLARE @PStart INT = $PARTITION.pf_CheckIn_Quarterly(@TuLuc);
      DECLARE @PEnd   INT = $PARTITION.pf_CheckIn_Quarterly(DATEADD(SECOND, -1, @DenLucExclusive));

      IF @MaHV IS NULL
      BEGIN
        SELECT
          ISNULL((SELECT SUM(TongLuotVao) FROM dbo.THONG_KE_LAP_DAY_KHUNG_GIO WHERE Ngay BETWEEN @TuNgayD AND @DenNgayD AND (@MaCN IS NULL OR MaCN = @MaCN)), 0) AS TongLuotKhoangLoc,
          ISNULL((SELECT COUNT(*) FROM dbo.LUOT_CHECK_IN_DANG_MO WHERE (@MaCN IS NULL OR MaCN = @MaCN)), 0) AS DangMoKhoangLoc,
          @PStart AS MinPartitionHit,
          @PEnd   AS MaxPartitionHit;
      END
      ELSE
      BEGIN
        SELECT
          COUNT(*) AS TongLuotKhoangLoc,
          SUM(CASE WHEN ci.ThoiGianRa IS NULL THEN 1 ELSE 0 END) AS DangMoKhoangLoc,
          @PStart AS MinPartitionHit,
          @PEnd   AS MaxPartitionHit
        FROM dbo.CHECK_IN ci
        WHERE ci.MaHV = @MaHV
          AND ci.ThoiGianVao >= @TuLuc
          AND ci.ThoiGianVao <  @DenLucExclusive
          AND (@MaCN IS NULL OR ci.MaCN = @MaCN);
      END

      -- RS2: So do 7 Filegroups trong sys.partitions
      SELECT
        p.partition_number AS PartitionNo,
        fg.name AS FilegroupName,
        p.rows AS SoDong,
        CASE WHEN p.partition_number BETWEEN @PStart AND @PEnd THEN 1 ELSE 0 END AS IsScanned
      FROM sys.partitions p
      JOIN sys.indexes i ON i.object_id = p.object_id AND i.index_id = p.index_id
      JOIN sys.destination_data_spaces dds ON dds.partition_scheme_id = i.data_space_id AND dds.destination_id = p.partition_number
      JOIN sys.filegroups fg ON fg.data_space_id = dds.data_space_id
      WHERE p.object_id = OBJECT_ID(N'dbo.CHECK_IN') AND i.type IN (0, 1)
      ORDER BY p.partition_number;
    `);

    return {
      rows: rs.recordsets[0] || [],
      summary: rs.recordsets[1]?.[0] || { TongLuotKhoangLoc: 0, DangMoKhoangLoc: 0 },
      partitions: rs.recordsets[2] || [],
    };
  }

  // mode === 'old' (FitLifeHub_BCNF_Old: Clustered Index Scan tren bang don 570k dong)
  const rs = await r.query(`
    SET NOCOUNT ON;
    DECLARE @TuLuc DATETIME2(0) = CAST(COALESCE(TRY_CAST(@TuNgayStr AS DATE), '2026-12-10') AS DATETIME2(0));
    DECLARE @DenLucExclusive DATETIME2(0) = DATEADD(DAY, 1, CAST(COALESCE(TRY_CAST(@DenNgayStr AS DATE), '2026-12-16') AS DATETIME2(0)));

    SELECT TOP (@TopN)
      ci.MaCheckIn,
      ci.MaHV,
      hv.HoTen,
      hv.MaHang,
      c.MaCN,
      cn.TenCN,
      ci.MaCua,
      c.TenCua,
      CONVERT(VARCHAR(19), ci.ThoiGianVao, 126) AS ThoiGianVao,
      CASE WHEN ci.ThoiGianRa IS NOT NULL THEN CONVERT(VARCHAR(19), ci.ThoiGianRa, 126) ELSE NULL END AS ThoiGianRa,
      CASE WHEN ci.ThoiGianRa IS NOT NULL THEN DATEDIFF(MINUTE, ci.ThoiGianVao, ci.ThoiGianRa) ELSE NULL END AS ThoiLuongPhut,
      NULL AS PartitionNo
    FROM dbo.CHECK_IN ci
    JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
    JOIN dbo.CHI_NHANH cn    ON cn.MaCN = c.MaCN
    JOIN dbo.HOI_VIEN hv     ON hv.MaHV = ci.MaHV
    WHERE ci.ThoiGianVao >= @TuLuc
      AND ci.ThoiGianVao <  @DenLucExclusive
      AND (@MaCN IS NULL OR c.MaCN = @MaCN)
      AND (@MaHV IS NULL OR ci.MaHV = @MaHV OR hv.HoTen LIKE N'%' + @MaHV + N'%')
      AND (@OnlyOpen = 0 OR ci.ThoiGianRa IS NULL)
    ORDER BY ci.ThoiGianVao DESC;

    SELECT
      COUNT(*) AS TongLuotKhoangLoc,
      SUM(CASE WHEN ci.ThoiGianRa IS NULL THEN 1 ELSE 0 END) AS DangMoKhoangLoc,
      NULL AS MinPartitionHit,
      NULL AS MaxPartitionHit
    FROM dbo.CHECK_IN ci
    JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
    WHERE ci.ThoiGianVao >= @TuLuc
      AND ci.ThoiGianVao <  @DenLucExclusive
      AND (@MaCN IS NULL OR c.MaCN = @MaCN)
      AND (@MaHV IS NULL OR ci.MaHV = @MaHV);
  `);

  return {
    rows: rs.recordsets[0] || [],
    summary: rs.recordsets[1]?.[0] || { TongLuotKhoangLoc: 0, DangMoKhoangLoc: 0 },
    partitions: [],
  };
}

router.get('/checkin/history', requireRoles(...REPORT_ROLES), async (req, res, next) => {
  try {
    const maCN = String(req.query.maCN || 'CN01').trim();
    const maHV = req.query.maHV ? String(req.query.maHV).trim() : '';
    const tuNgay = normalizeDateStr(req.query.tuNgay, '2026-12-10');
    const denNgay = normalizeDateStr(req.query.denNgay, '2026-12-16');
    const onlyOpen = String(req.query.onlyOpen || '').toLowerCase() === 'true';
    const limit = Math.min(Math.max(Number(req.query.limit || 50), 10), 200);

    const timed = await runTimedQuery(req.dbMode, (pool, sql, mode) =>
      queryHistoryOnPool(pool, sql, mode, { maCN, maHV, tuNgay, denNgay, onlyOpen, limit })
    );

    return sendSuccess(res, {
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
      message: `Đã tải ${timed.data.rows.length} dòng lịch sử ra/vào (${tuNgay} → ${denNgay}).`,
      data: {
        ...timed.data,
        filters: { maCN, maHV, tuNgay, denNgay, onlyOpen, limit },
      },
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// 4. GET /api/reports/occupancy — Báo cáo Tỷ lệ lấp đầy theo khung giờ (KB09)
// ============================================================================
async function queryOccupancyOnPool(pool, sql, mode, { maCN, tuNgay, denNgay }) {
  const r = pool
    .request()
    .input('MaCN', sql.VarChar(20), maCN && maCN !== 'ALL' ? maCN : null)
    .input('TuNgayStr', sql.VarChar(10), tuNgay)
    .input('DenNgayStr', sql.VarChar(10), denNgay);

  if (mode === 'new') {
    const rs = await r.query(`
      DECLARE @Tu DATE  = COALESCE(TRY_CAST(@TuNgayStr AS DATE), '2026-12-10');
      DECLARE @Den DATE = COALESCE(TRY_CAST(@DenNgayStr AS DATE), '2026-12-16');
      EXEC dbo.usp_BaoCaoTiLeLapDay @MaCN = @MaCN, @TuNgay = @Tu, @DenNgay = @Den;
    `);
    return {
      dailySlots: rs.recordsets[0] || [],
      hourlySummary: rs.recordsets[1] || [],
      sourceTable: 'dbo.THONG_KE_LAP_DAY_KHUNG_GIO (usp_BaoCaoTiLeLapDay)',
    };
  }

  // mode === 'old' (FitLifeHub_BCNF_Old: Quet truc tiep 570.000 dong CHECK_IN + GROUP BY)
  const rs = await r.query(`
    SET NOCOUNT ON;
    DECLARE @Tu DATE  = COALESCE(TRY_CAST(@TuNgayStr AS DATE), '2026-12-10');
    DECLARE @Den DATE = COALESCE(TRY_CAST(@DenNgayStr AS DATE), '2026-12-16');
    DECLARE @TuLuc DATETIME2(0) = CAST(@Tu AS DATETIME2(0));
    DECLARE @DenLucExclusive DATETIME2(0) = DATEADD(DAY, 1, CAST(@Den AS DATETIME2(0)));

    -- Tinh chi tiet Ngay x KhungGio x Chi nhanh truc tiep tu CHECK_IN goc
    ;WITH RawSlots AS (
      SELECT
        CAST(ci.ThoiGianVao AS DATE) AS Ngay,
        DATEPART(HOUR, ci.ThoiGianVao) AS KhungGio,
        cn.MaCN,
        cn.TenCN,
        COUNT(*) AS TongLuotVao,
        COUNT(*) AS SoNguoiDongThoiMax,
        cn.SucChuaToiDa AS SucChuaSnapshot,
        CAST(100.0 * COUNT(*) / NULLIF(cn.SucChuaToiDa, 0) AS DECIMAL(5, 2)) AS TyLeLapDayPct
      FROM dbo.CHECK_IN ci
      JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
      JOIN dbo.CHI_NHANH cn    ON cn.MaCN = c.MaCN
      WHERE ci.ThoiGianVao >= @TuLuc
        AND ci.ThoiGianVao <  @DenLucExclusive
        AND (@MaCN IS NULL OR cn.MaCN = @MaCN)
      GROUP BY CAST(ci.ThoiGianVao AS DATE), DATEPART(HOUR, ci.ThoiGianVao), cn.MaCN, cn.TenCN, cn.SucChuaToiDa
    )
    SELECT * FROM RawSlots
    ORDER BY Ngay DESC, KhungGio ASC, MaCN ASC;

    -- Tong hop theo KhungGio 0..23
    ;WITH RawSlots2 AS (
      SELECT
        CAST(ci.ThoiGianVao AS DATE) AS Ngay,
        DATEPART(HOUR, ci.ThoiGianVao) AS KhungGio,
        cn.MaCN,
        COUNT(*) AS TongLuotVao,
        CAST(100.0 * COUNT(*) / NULLIF(cn.SucChuaToiDa, 0) AS DECIMAL(5, 2)) AS TyLePct
      FROM dbo.CHECK_IN ci
      JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = ci.MaCua
      JOIN dbo.CHI_NHANH cn    ON cn.MaCN = c.MaCN
      WHERE ci.ThoiGianVao >= @TuLuc
        AND ci.ThoiGianVao <  @DenLucExclusive
        AND (@MaCN IS NULL OR cn.MaCN = @MaCN)
      GROUP BY CAST(ci.ThoiGianVao AS DATE), DATEPART(HOUR, ci.ThoiGianVao), cn.MaCN, cn.SucChuaToiDa
    )
    SELECT
      KhungGio,
      SUM(TongLuotVao) AS TongLuotVao,
      MAX(TongLuotVao) AS DinhDongThoiMax,
      CAST(AVG(TyLePct) AS DECIMAL(5, 2)) AS TyLeLapDayTrungBinhPct
    FROM RawSlots2
    GROUP BY KhungGio
    ORDER BY KhungGio ASC;
  `);

  return {
    dailySlots: rs.recordsets[0] || [],
    hourlySummary: rs.recordsets[1] || [],
    sourceTable: 'dbo.CHECK_IN JOIN CUA_KIEM_SOAT (Quét trực tiếp 570.000 dòng)',
  };
}

router.get('/reports/occupancy', requireRoles(...REPORT_ROLES), async (req, res, next) => {
  try {
    const maCN = String(req.query.maCN || 'CN01').trim();
    const tuNgay = normalizeDateStr(req.query.tuNgay, '2026-12-10');
    const denNgay = normalizeDateStr(req.query.denNgay, '2026-12-16');

    const timed = await runTimedQuery(req.dbMode, (pool, sql, mode) =>
      queryOccupancyOnPool(pool, sql, mode, { maCN, tuNgay, denNgay })
    );

    return sendSuccess(res, {
      dbMode: timed.dbMode,
      executionTimeMs: timed.executionTimeMs,
      message: `Đã tổng hợp mật độ lấp đầy (${tuNgay} → ${denNgay}).`,
      data: {
        ...timed.data,
        filters: { maCN, tuNgay, denNgay },
      },
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// 4b. GET /api/reports/occupancy/compare — Đo đối chiếu 1-click KB02 + KB09
// ============================================================================
router.get('/reports/occupancy/compare', requireRoles(...REPORT_ROLES), async (req, res, next) => {
  try {
    const maCN = String(req.query.maCN || 'CN01').trim();
    const maHV = req.query.maHV ? String(req.query.maHV).trim() : '';
    const tuNgay = normalizeDateStr(req.query.tuNgay, '2026-12-10');
    const denNgay = normalizeDateStr(req.query.denNgay, '2026-12-16');

    const oldOcc = await runTimedQuery('old', (pool, sql) =>
      queryOccupancyOnPool(pool, sql, 'old', { maCN, tuNgay, denNgay })
    );
    const newOcc = await runTimedQuery('new', (pool, sql) =>
      queryOccupancyOnPool(pool, sql, 'new', { maCN, tuNgay, denNgay })
    );

    const oldHist = await runTimedQuery('old', (pool, sql) =>
      queryHistoryOnPool(pool, sql, 'old', { maCN, maHV, tuNgay, denNgay, onlyOpen: false, limit: 50 })
    );
    const newHist = await runTimedQuery('new', (pool, sql) =>
      queryHistoryOnPool(pool, sql, 'new', { maCN, maHV, tuNgay, denNgay, onlyOpen: false, limit: 50 })
    );

    const currentOcc = req.dbMode === 'old' ? oldOcc : newOcc;
    return sendSuccess(res, {
      dbMode: req.dbMode,
      executionTimeMs: currentOcc.executionTimeMs,
      message: `Đo đối chiếu xong: Lấp đầy ${oldOcc.executionTimeMs} ms → ${newOcc.executionTimeMs} ms | Lịch sử ${oldHist.executionTimeMs} ms → ${newHist.executionTimeMs} ms.`,
      data: {
        occupancy: {
          oldMs: oldOcc.executionTimeMs,
          newMs: newOcc.executionTimeMs,
          speedup:
            newOcc.executionTimeMs > 0
              ? Number((oldOcc.executionTimeMs / newOcc.executionTimeMs).toFixed(1))
              : null,
        },
        history: {
          oldMs: oldHist.executionTimeMs,
          newMs: newHist.executionTimeMs,
          speedup:
            newHist.executionTimeMs > 0
              ? Number((oldHist.executionTimeMs / newHist.executionTimeMs).toFixed(1))
              : null,
        },
      },
    });
  } catch (err) {
    return next(err);
  }
});

export default router;
