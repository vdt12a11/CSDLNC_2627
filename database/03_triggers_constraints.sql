-- ============================================================================
-- 03_triggers_constraints.sql
-- Muc dich: Cai dat he thong Trigger Set-based (an toan da dong) bao toan RBTV
-- & dong bo du lieu dan xuat tren FitLifeHub_Physical_New (Tang 2 phong thu).
-- ============================================================================

USE FitLifeHub_Physical_New;
GO

SET ANSI_NULLS ON;
SET QUOTED_IDENTIFIER ON;
GO

-- ============================================================================
-- [SLICE 1 - TUNG: TRIGGERS CHECK_IN, CUA_KIEM_SOAT, DANG_KY_GOI] (TUNG-01)
-- Pham vi RBTV: RB07, RB08, RB16, RB21, RB22, NSBR10, NSBR12
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1.1. TRG_CUA_KIEM_SOAT_ImmutableBranch (NSBR10, NSBR12)
--  - Giu nguyen MaCN cua cua da co luot CHECK_IN (muon chuyen chi nhanh
--    phai cap MaCua moi tai chi nhanh moi).
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CUA_KIEM_SOAT_ImmutableBranch
ON dbo.CUA_KIEM_SOAT
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF NOT UPDATE(MaCN) RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaCua = i.MaCua
        WHERE i.MaCN <> d.MaCN
          AND EXISTS (SELECT 1 FROM dbo.CHECK_IN ci WHERE ci.MaCua = i.MaCua)
    )
    BEGIN
        RAISERROR (N'[NSBR10/NSBR12] Khong duoc doi MaCN cua cua kiem soat da phat sinh luot Check-in.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 1.2. TRG_CHECK_IN_ValidateInsertAndOpen (RB07, RB08, RB16, RB21, RB22, NSBR10)
--  - Kiem tra cua kiem soat dang 'Hoạt động' (Composite FK da khoa dung MaCN).
--  - Kiem tra chi nhanh dang 'Hoạt động' & ThoiGianVao trong gio mo cua (neu co CHI_NHANH).
--  - Kiem tra hoi vien dang 'Hoạt động' (neu co HOI_VIEN) va co it nhat 1
--    DANG_KY_GOI dang 'Hoạt động', con hieu luc tai ThoiGianVao, thuoc dich vu
--    chi nhanh dang cung cap (neu co DICH_VU_CHI_NHANH).
--  - RB21: Chan hoi vien co > 1 luot dang mo (ThoiGianRa IS NULL) va tu dong bo
--    luot mo vao LUOT_CHECK_IN_DANG_MO.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CHECK_IN_ValidateInsertAndOpen
ON dbo.CHECK_IN
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    -- Cho phep bo qua khi dang chay script bulk seed du lieu gia lap (TUNG-02)
    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- 1. Cua kiem soat phai dang 'Hoạt động' (RB08, NSBR10)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.CUA_KIEM_SOAT c ON c.MaCua = i.MaCua AND c.MaCN = i.MaCN
        WHERE c.TrangThai <> N'Hoạt động'
    )
    BEGIN
        RAISERROR (N'[NSBR10] Chi duoc ghi luot Check-in tai cua kiem soat dang Hoạt động.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 2. Chi nhanh phai dang 'Hoạt động' va ThoiGianVao nam trong gio mo cua (NSBR10)
    IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.CHI_NHANH cn ON cn.MaCN = i.MaCN
            WHERE cn.TrangThai <> N'Hoạt động'
               OR CAST(i.ThoiGianVao AS TIME(0)) < cn.GioMoCua
               OR CAST(i.ThoiGianVao AS TIME(0)) > cn.GioDongCua
        )
        BEGIN
            RAISERROR (N'[NSBR10] Chi nhanh khong hoat dong hoac ThoiGianVao nam ngoai gio mo cua.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- 3. Hoi vien phai dang 'Hoạt động' (RB07, RB22)
    IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.HOI_VIEN hv ON hv.MaHV = i.MaHV
            WHERE hv.TrangThai <> N'Hoạt động'
        )
        BEGIN
            RAISERROR (N'[RB22] Hoi vien khong o trang thai Hoạt động, khong the Check-in.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- 4. Hoi vien phai co it nhat 1 DANG_KY_GOI hop le tai ThoiGianVao (RB22)
    IF OBJECT_ID(N'dbo.DICH_VU_CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.DANG_KY_GOI dk
                JOIN dbo.DICH_VU_CHI_NHANH dvcn
                    ON dvcn.MaCN = i.MaCN
                   AND dvcn.MaLoaiDV = dk.MaLoaiDV
                WHERE dk.MaHV = i.MaHV
                  AND dk.TrangThai = N'Hoạt động'
                  AND CAST(i.ThoiGianVao AS DATE) BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
                  AND (
                      dk.SoBuoiPTConLai IS NULL
                      OR dk.SoBuoiPTConLai > 0
                      OR (
                          OBJECT_ID(N'dbo.LICH_HEN_PT', N'U') IS NOT NULL
                          AND EXISTS (
                              SELECT 1
                              FROM dbo.LICH_HEN_PT lh
                              WHERE lh.MaDK = dk.MaDK
                                AND lh.TrangThai = N'Đã đặt'
                                AND CAST(lh.BatDau AS DATE) = CAST(i.ThoiGianVao AS DATE)
                          )
                      )
                  )
                  AND dvcn.TuLuc <= i.ThoiGianVao
                  AND (dvcn.DenLuc IS NULL OR i.ThoiGianVao < dvcn.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N'[RB22] Hoi vien khong co goi hop le hoac chi nhanh khong cung cap dich vu tai thoi diem vao.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END
    ELSE
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.DANG_KY_GOI dk
                WHERE dk.MaHV = i.MaHV
                  AND dk.TrangThai = N'Hoạt động'
                  AND CAST(i.ThoiGianVao AS DATE) BETWEEN dk.NgayBatDau AND dk.NgayKetThuc
                  AND (
                      dk.SoBuoiPTConLai IS NULL
                      OR dk.SoBuoiPTConLai > 0
                      OR (
                          OBJECT_ID(N'dbo.LICH_HEN_PT', N'U') IS NOT NULL
                          AND EXISTS (
                              SELECT 1
                              FROM dbo.LICH_HEN_PT lh
                              WHERE lh.MaDK = dk.MaDK
                                AND lh.TrangThai = N'Đã đặt'
                                AND CAST(lh.BatDau AS DATE) = CAST(i.ThoiGianVao AS DATE)
                          )
                      )
                  )
            )
        )
        BEGIN
            RAISERROR (N'[RB22] Hoi vien khong co dang ky goi con hieu luc tai thoi diem vao.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- 5. RB21: Chan insert > 1 luot mo cho cung 1 MaHV trong batch hoac da co luot mo
    IF EXISTS (
        SELECT 1
        FROM inserted i
        WHERE i.ThoiGianRa IS NULL
        GROUP BY i.MaHV
        HAVING COUNT(*) > 1
    )
    BEGIN
        RAISERROR (N'[RB21] Mot hoi vien khong duoc co nhieu hon 1 luot Check-in dang mo.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LUOT_CHECK_IN_DANG_MO lm ON lm.MaHV = i.MaHV
        WHERE i.ThoiGianRa IS NULL
    )
    BEGIN
        RAISERROR (N'[RB21] Hoi vien da co luot Check-in dang mo (chua Check-out).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- 6. Dong bo cac luot dang mo vao LUOT_CHECK_IN_DANG_MO
    INSERT INTO dbo.LUOT_CHECK_IN_DANG_MO (MaHV, MaCheckIn, MaCN, MaCua, ThoiGianVao)
    SELECT i.MaHV, i.MaCheckIn, i.MaCN, i.MaCua, i.ThoiGianVao
    FROM inserted i
    WHERE i.ThoiGianRa IS NULL;
END;
GO

-- ----------------------------------------------------------------------------
-- 1.3. TRG_CHECK_IN_UpdateAndImmutable (RB16, RB21 & Bat bien Partition Key)
--  - Chan sua ThoiGianVao (Partition Key), MaHV, MaCN, MaCua sau khi ghi nhan.
--  - Khi Check-out (ThoiGianRa: NULL -> non-NULL): xoa khoi LUOT_CHECK_IN_DANG_MO.
--  - Khi mo lai luot (ThoiGianRa: non-NULL -> NULL): kiem tra RB21 va chen lai.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CHECK_IN_UpdateAndImmutable
ON dbo.CHECK_IN
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(MaHV) OR UPDATE(MaCN) OR UPDATE(MaCua) OR UPDATE(ThoiGianVao)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaCheckIn = i.MaCheckIn
            WHERE i.MaHV <> d.MaHV
               OR i.MaCN <> d.MaCN
               OR i.MaCua <> d.MaCua
               OR i.ThoiGianVao <> d.ThoiGianVao
        )
        BEGIN
            RAISERROR (N'[Partition/Audit] Khong duoc sua MaHV, MaCN, MaCua hoac ThoiGianVao cua luot Check-in.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    IF UPDATE(ThoiGianRa)
    BEGIN
        -- Xoa cac luot da Check-out khoi bang LUOT_CHECK_IN_DANG_MO
        DELETE lm
        FROM dbo.LUOT_CHECK_IN_DANG_MO lm
        JOIN inserted i ON i.MaCheckIn = lm.MaCheckIn
        WHERE i.ThoiGianRa IS NOT NULL;

        -- Neu co dong mo lai (ThoiGianRa chuyen ve NULL), kiem tra RB21
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaCheckIn = i.MaCheckIn
            JOIN dbo.LUOT_CHECK_IN_DANG_MO lm ON lm.MaHV = i.MaHV
            WHERE d.ThoiGianRa IS NOT NULL AND i.ThoiGianRa IS NULL
        )
        BEGIN
            RAISERROR (N'[RB21] Khong the mo lai luot Check-in vi hoi vien dang co luot mo khac.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        INSERT INTO dbo.LUOT_CHECK_IN_DANG_MO (MaHV, MaCheckIn, MaCN, MaCua, ThoiGianVao)
        SELECT i.MaHV, i.MaCheckIn, i.MaCN, i.MaCua, i.ThoiGianVao
        FROM inserted i
        JOIN deleted d ON d.MaCheckIn = i.MaCheckIn
        WHERE d.ThoiGianRa IS NOT NULL AND i.ThoiGianRa IS NULL;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 1.4. TRG_CHECK_IN_BlockDelete (NSBR12 - Khong xoa cung lich su Check-in)
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CHECK_IN_BlockDelete
ON dbo.CHECK_IN
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    RAISERROR (N'[NSBR12] Khong duoc xoa cung du lieu lich su Check-in.', 16, 1);
    ROLLBACK TRANSACTION;
END;
GO

-- ----------------------------------------------------------------------------
-- 1.5. TRG_DANG_KY_GOI_ImmutableFK
--  - Bao ve cac cot FK/phi chuan hoa (MaHV, MaGoi, MaLoaiDV, MaHD, MaCTHD)
--    khong bi sua sau khi da phat sinh DANG_KY_GOI.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_DANG_KY_GOI_ImmutableFK
ON dbo.DANG_KY_GOI
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(MaHV) OR UPDATE(MaGoi) OR UPDATE(MaLoaiDV) OR UPDATE(MaHD) OR UPDATE(MaCTHD)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaDK = i.MaDK
            WHERE i.MaHV <> d.MaHV
               OR i.MaGoi <> d.MaGoi
               OR i.MaLoaiDV <> d.MaLoaiDV
               OR i.MaHD <> d.MaHD
               OR i.MaCTHD <> d.MaCTHD
        )
        BEGIN
            RAISERROR (N'[RB06] Khong duoc sua MaHV, MaGoi, MaLoaiDV, MaHD hoac MaCTHD cua DANG_KY_GOI da tao.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;
END;
GO

-- ============================================================================
-- [SLICE 2 - TUAN: TRIGGERS GOI_DICH_VU, DON_NHAP_HANG, TON_KHO, LICH_HEN_PT]
-- Pham vi RBTV: DV-02, DV-03, DV-06, DV-07, RB09, RB10, RB11, RB17, RB19,
--               RB20, RB23, RB24, RB25, RB26, NSBR07, NSBR08, NSBR12
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 2.1. TRG_GOI_DICH_VU_Validate (DV-02 & RB24)
--  - Goi loai 'PT 1-1' bat buoc SoBuoiPT > 0.
--  - Goi khong phai PT bat buoc ThoiHan > 0 va SoBuoiPT IS NULL hoac = 0.
--  - Cam sua SoBuoiPT cua goi da phat sinh DANG_KY_GOI (RB24).
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_GOI_DICH_VU_Validate
ON dbo.GOI_DICH_VU
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    -- DV-02: Kiem tra cau hinh goi theo LOAI_DICH_VU
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = i.MaLoaiDV
        WHERE (
            (ldv.TenLoaiDV LIKE N'%PT%' AND (i.SoBuoiPT IS NULL OR i.SoBuoiPT <= 0))
            OR
            (ldv.TenLoaiDV NOT LIKE N'%PT%' AND (i.ThoiHan IS NULL OR i.ThoiHan <= 0 OR ISNULL(i.SoBuoiPT, 0) > 0))
        )
    )
    BEGIN
        RAISERROR (N'[DV-02] Goi PT 1-1 bat buoc co SoBuoiPT > 0; goi the thang/nam bat buoc co ThoiHan > 0 va khong co buoi PT.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB24: Cam sua SoBuoiPT hoac MaLoaiDV cua goi da ban (da co DANG_KY_GOI)
    IF UPDATE(SoBuoiPT) OR UPDATE(MaLoaiDV)
    BEGIN
        IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
        BEGIN
            IF EXISTS (
                SELECT 1
                FROM inserted i
                JOIN deleted d ON d.MaGoi = i.MaGoi
                WHERE (ISNULL(i.SoBuoiPT, -1) <> ISNULL(d.SoBuoiPT, -1) OR i.MaLoaiDV <> d.MaLoaiDV)
                  AND EXISTS (SELECT 1 FROM dbo.DANG_KY_GOI dk WHERE dk.MaGoi = i.MaGoi)
            )
            BEGIN
                RAISERROR (N'[RB24] Khong duoc sua SoBuoiPT hoac MaLoaiDV cua goi dich vu da phat sinh dang ky. Hay tao goi moi.', 16, 1);
                ROLLBACK TRANSACTION;
                RETURN;
            END;
        END;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.2. TRG_DON_NHAP_HANG_CongKhoVaTheKho (DV-03, DV-06, DV-07)
--  - Khi chen DON_NHAP_HANG moi: tu dong cong TON_KHO.SoLuong va sinh dong
--    the kho tuong ung trong LICH_SU_TON_KHO (Set-based, an toan nhieu dong).
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_DON_NHAP_HANG_CongKhoVaTheKho
ON dbo.DON_NHAP_HANG
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    -- Cho phep bo qua khi dang chay script bulk seed du lieu gia lap
    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- Cong don theo tung cap (MaCN, MaSP) neu chen nhieu don nhap cung luc
    ;WITH TongNhap AS (
        SELECT MaCN, MaSP, SUM(SoLuong) AS TongSLNhap
        FROM inserted
        GROUP BY MaCN, MaSP
    )
    UPDATE tk
    SET tk.SoLuong     = tk.SoLuong + tn.TongSLNhap,
        tk.TrangThai   = CASE WHEN tk.TrangThai = N'Hết hàng' THEN N'Đang bán' ELSE tk.TrangThai END,
        tk.NgayCapNhat = SYSDATETIME()
    FROM dbo.TON_KHO tk
    JOIN TongNhap tn ON tn.MaCN = tk.MaCN AND tn.MaSP = tk.MaSP;

    -- Ghi the kho vao LICH_SU_TON_KHO
    INSERT INTO dbo.LICH_SU_TON_KHO (
        MaCN, MaSP, ThoiDiem, LoaiBienDong,
        SoLuongThayDoi, SoLuongSauBienDong,
        MaChungTu, MaNVThucHien, LyDo
    )
    SELECT
        i.MaCN,
        i.MaSP,
        i.NgayNhap,
        N'Nhập kho',
        i.SoLuong,
        tk.SoLuong,
        i.MaDonNhap,
        i.MaNVNhap,
        ISNULL(i.GhiChu, N'Nhập hàng bổ sung theo đơn ' + i.MaDonNhap)
    FROM inserted i
    JOIN dbo.TON_KHO tk ON tk.MaCN = i.MaCN AND tk.MaSP = i.MaSP;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.3. TRG_DON_NHAP_HANG_BatBien (Chong sua/xoa chung tu kho da ghi so)
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_DON_NHAP_HANG_BatBien
ON dbo.DON_NHAP_HANG
AFTER UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    RAISERROR (N'[KHO] Chung tu nhap hang da ghi so khong duoc phep sua hoac xoa truc tiep. Hay lap phieu dieu chinh ton kho.', 16, 1);
    ROLLBACK TRANSACTION;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.4. TRG_LICH_HEN_PT_AfterInsert (RB10, RB19, RB20, RB23, RB24, NSBR07, NSBR08)
--  - RB19: Lich moi tao phai co TrangThai = 'Đã đặt'.
--  - NSBR08: Lich tap phai nam trong cung 1 ngay va trong gio mo cua CHI_NHANH.
--  - RB23: Goi dang ky phai con hieu luc, dang 'Hoạt động', loai PT 1-1.
--  - RB10 / NSBR07: HLV phai dang cong tac chuc vu 'HLV' tai dung MaCN trong
--    suot buoi tap, va CN dang cung cap dich vu PT.
--  - RB20: Khong trung gio voi lich chua huy khac cua cung HLV.
--  - RB24: Tu dong tru 1 buoi PT (SoBuoiPTConLai) tren DANG_KY_GOI.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_AfterInsert
ON dbo.LICH_HEN_PT
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;

    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- RB19: Lich hen PT moi tao bat buoc o trang thai 'Đã đặt'
    IF EXISTS (SELECT 1 FROM inserted WHERE TrangThai <> N'Đã đặt')
    BEGIN
        RAISERROR (N'[RB19] Lich hen PT moi tao bat buoc phai co trang thai "Đã đặt".', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- NSBR08: BatDau va KetThuc trong cung 1 ngay va nam trong gio mo cua chi nhanh
    IF OBJECT_ID(N'dbo.CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.CHI_NHANH cn ON cn.MaCN = i.MaCN
            WHERE CAST(i.BatDau AS DATE) <> CAST(i.KetThuc AS DATE)
               OR CAST(i.BatDau AS TIME) < cn.GioMoCua
               OR CAST(i.KetThuc AS TIME) > cn.GioDongCua
               OR cn.TrangThai <> N'Hoạt động'
        )
        BEGIN
            RAISERROR (N'[NSBR08] Lich hen PT phai nam trong cung ngay va trong gio hoat dong cua chi nhanh dang mo cua.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB23: DANG_KY_GOI phai dang 'Hoạt động', la goi PT 1-1, va buoi tap nam trong thoi han goi
    IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.DANG_KY_GOI dk ON dk.MaDK = i.MaDK
            JOIN dbo.GOI_DICH_VU g  ON g.MaGoi = dk.MaGoi
            WHERE dk.TrangThai <> N'Hoạt động'
               OR ISNULL(g.SoBuoiPT, 0) <= 0
               OR CAST(i.BatDau AS DATE) < dk.NgayBatDau
               OR CAST(i.KetThuc AS DATE) > dk.NgayKetThuc
        )
        BEGIN
            RAISERROR (N'[RB23] Dang ky goi PT khong hop le, khong phai goi PT 1-1, da huy hoac thoi gian tap nam ngoai han goi.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB10 & NSBR07: HLV phai co khoang cong tac chuc vu 'HLV' tai dung MaCN bao phu [BatDau, KetThuc]
    IF OBJECT_ID(N'dbo.LICH_SU_CONG_TAC', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.LICH_SU_CONG_TAC ct
                WHERE ct.MaNV = i.MaHLV
                  AND ct.MaCN = i.MaCN
                  AND ct.ChucVu = N'HLV'
                  AND ct.TuLuc <= i.BatDau
                  AND (ct.DenLuc IS NULL OR i.KetThuc <= ct.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N'[RB10/NSBR07] Nhan vien phu trach khong co khoang cong tac chuc vu HLV tai chi nhanh nay trong suot buoi tap.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- NSBR07 (ve 2): Chi nhanh phai cung cap dich vu PT trong toan bo buoi tap
    IF OBJECT_ID(N'dbo.DICH_VU_CHI_NHANH', N'U') IS NOT NULL
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            WHERE NOT EXISTS (
                SELECT 1
                FROM dbo.DICH_VU_CHI_NHANH dvcn
                JOIN dbo.LOAI_DICH_VU ldv ON ldv.MaLoaiDV = dvcn.MaLoaiDV
                WHERE dvcn.MaCN = i.MaCN
                  AND ldv.TenLoaiDV LIKE N'%PT%'
                  AND dvcn.TuLuc <= i.BatDau
                  AND (dvcn.DenLuc IS NULL OR i.KetThuc <= dvcn.DenLuc)
            )
        )
        BEGIN
            RAISERROR (N'[NSBR07] Chi nhanh khong cung cap dich vu PT trong khung gio nay.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB20: Khong duoc co 2 lich chua huy cua cung HLV giao nhau (a.BatDau < b.KetThuc AND b.BatDau < a.KetThuc)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.LICH_HEN_PT lh
          ON lh.MaHLV = i.MaHLV
         AND lh.MaLich <> i.MaLich
         AND lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
         AND i.BatDau < lh.KetThuc
         AND lh.BatDau < i.KetThuc
    )
    BEGIN
        RAISERROR (N'[RB20] HLV da co lich hen trung khung gio nay (chong Overbooking).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB24: Giu 1 buoi PT (tru SoBuoiPTConLai) - CHECK (SoBuoiPTConLai >= 0) chan am
    IF OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
    BEGIN
        ;WITH SoBuoiDat AS (
            SELECT MaDK, COUNT(*) AS SoBuoi
            FROM inserted
            GROUP BY MaDK
        )
        UPDATE dk
        SET dk.SoBuoiPTConLai = dk.SoBuoiPTConLai - s.SoBuoi
        FROM dbo.DANG_KY_GOI dk
        JOIN SoBuoiDat s ON s.MaDK = dk.MaDK;

        IF EXISTS (
            SELECT 1
            FROM dbo.DANG_KY_GOI dk
            JOIN inserted i ON i.MaDK = dk.MaDK
            WHERE dk.SoBuoiPTConLai < 0
        )
        BEGIN
            RAISERROR (N'[RB14/RB24] Dang ky goi PT khong du so buoi con lai de dat lich.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.5. TRG_LICH_HEN_PT_AfterUpdate (RB20, RB24, RB25, RB26, Bat bien Snapshot)
--  - RB25: Chi lich 'Đã đặt' moi duoc chuyen sang 'Hủy' va phai truoc gio BatDau.
--          Lich 'Đã hoàn thành' va 'Hủy' cam chuyen nguoc trang thai.
--  - RB26: Chi lich 'Đã đặt' moi duoc chuyen sang 'Đã hoàn thành' khi >= KetThuc.
--  - Bat bien Snapshot: Lich 'Đã hoàn thành' chi duoc cap nhat DiemDanhGia/NhanXetHV.
--  - RB24: Chuyen tu 'Đã đặt' -> 'Hủy' thi tu dong hoan +1 buoi vao DANG_KY_GOI.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_AfterUpdate
ON dbo.LICH_HEN_PT
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- RB25 & RB26: Kiem tra chuyen trang thai hop le
    IF UPDATE(TrangThai)
    BEGIN
        -- Cam chuyen trang thai tu 'Đã hoàn thành' hoac 'Hủy' sang trang thai khac
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai <> i.TrangThai
              AND d.TrangThai IN (N'Đã hoàn thành', N'Hủy')
        )
        BEGIN
            RAISERROR (N'[RB25/RB26] Lich hen da hoan thanh hoac da huy khong duoc phep chuyen sang trang thai khac.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        -- RB25: Huy lich phai truoc gio BatDau
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N'Đã đặt'
              AND i.TrangThai = N'Hủy'
              AND SYSDATETIME() >= d.BatDau
        )
        BEGIN
            RAISERROR (N'[RB25] Chi duoc huy lich hen PT truoc gio bat dau buoi tap.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;

        -- RB26: Hoan thanh lich chi duoc thuc hien khi buoi tap da ket thuc
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N'Đã đặt'
              AND i.TrangThai = N'Đã hoàn thành'
              AND SYSDATETIME() < i.KetThuc
        )
        BEGIN
            RAISERROR (N'[RB26] Chi duoc xac nhan "Đã hoàn thành" sau khi buoi tap da ket thuc.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- Bat bien du lieu lich su & Snapshot cho buoi tap da hoan thanh (NSBR12)
    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaLich = i.MaLich
        WHERE d.TrangThai = N'Đã hoàn thành'
          AND (
              i.MaHV <> d.MaHV
              OR i.MaHLV <> d.MaHLV
              OR i.MaCN <> d.MaCN
              OR i.MaDK <> d.MaDK
              OR i.BatDau <> d.BatDau
              OR i.KetThuc <> d.KetThuc
              OR ISNULL(i.MaCongTacSnapshot, '') <> ISNULL(d.MaCongTacSnapshot, '')
              OR ISNULL(i.DonGiaHoaHongSnapshot, -1) <> ISNULL(d.DonGiaHoaHongSnapshot, -1)
          )
    )
    BEGIN
        RAISERROR (N'[NSBR12] Buoi tap PT da hoan thanh duoc khoa bat bien (chi duoc cap nhat DiemDanhGia / NhanXetHV).', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    -- RB20: Neu doi HLV hoac doi khung gio tren lich chua huy -> kiem tra lai trung gio
    IF UPDATE(MaHLV) OR UPDATE(BatDau) OR UPDATE(KetThuc)
    BEGIN
        IF EXISTS (
            SELECT 1
            FROM inserted i
            JOIN dbo.LICH_HEN_PT lh
              ON lh.MaHLV = i.MaHLV
             AND lh.MaLich <> i.MaLich
             AND lh.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
             AND i.TrangThai IN (N'Đã đặt', N'Đã hoàn thành')
             AND i.BatDau < lh.KetThuc
             AND lh.BatDau < i.KetThuc
        )
        BEGIN
            RAISERROR (N'[RB20] Cap nhat khung gio bi trung voi lich hen khac cua cung HLV.', 16, 1);
            ROLLBACK TRANSACTION;
            RETURN;
        END;
    END;

    -- RB24: Hoan +1 buoi PT khi lich chuyen tu 'Đã đặt' -> 'Hủy'
    IF UPDATE(TrangThai) AND OBJECT_ID(N'dbo.DANG_KY_GOI', N'U') IS NOT NULL
    BEGIN
        ;WITH SoBuoiHoan AS (
            SELECT i.MaDK, COUNT(*) AS SoBuoi
            FROM inserted i
            JOIN deleted d ON d.MaLich = i.MaLich
            WHERE d.TrangThai = N'Đã đặt' AND i.TrangThai = N'Hủy'
            GROUP BY i.MaDK
        )
        UPDATE dk
        SET dk.SoBuoiPTConLai = dk.SoBuoiPTConLai + h.SoBuoi
        FROM dbo.DANG_KY_GOI dk
        JOIN SoBuoiHoan h ON h.MaDK = dk.MaDK;
    END;
END;
GO

-- ----------------------------------------------------------------------------
-- 2.6. TRG_LICH_HEN_PT_BlockDelete (NSBR12 - Khong xoa cung lich PT)
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_LICH_HEN_PT_BlockDelete
ON dbo.LICH_HEN_PT
AFTER DELETE
AS
BEGIN
    SET NOCOUNT ON;
    RAISERROR (N'[NSBR12] Khong duoc xoa cung lich hen PT. Hay chuyen trang thai sang "Hủy" (neu truoc gio tap).', 16, 1);
    ROLLBACK TRANSACTION;
END;
GO


-- ============================================================================
-- [SLICE 3 - HIEU: LỊCH SỬ NHÂN SỰ, LƯƠNG, DỊCH VỤ] (HIEU-01)
-- NSBR02. [a,b) giao [c,d) khi a < d và c < b. NULL là vô hạn.
-- CHECK lo khoảng rỗng/đảo, UNIQUE lo trùng thời điểm bắt đầu theo khóa.
-- Join inserted với trạng thái sau câu lệnh để bắt cả hai dòng trong cùng một lô.
-- UPDLOCK, HOLDLOCK giữ khóa khi dò tìm xung đột tới cuối giao dịch.
-- ============================================================================

CREATE OR ALTER TRIGGER dbo.TRG_LSCT_HieuLuc
ON dbo.LICH_SU_CONG_TAC
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.LICH_SU_CONG_TAC AS c WITH (UPDLOCK, HOLDLOCK)
          ON c.MaNV = i.MaNV AND c.MaCongTac <> i.MaCongTac
         AND (c.DenLuc IS NULL OR i.TuLuc < c.DenLuc)
         AND (i.DenLuc IS NULL OR c.TuLuc < i.DenLuc)
    )
        THROW 51301, N'[NSBR03] Một nhân viên có hai khoảng công tác chồng lấn.', 1;

    -- Khác nhân viên vẫn phải kiểm tra trên cùng chi nhánh.
    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.LICH_SU_CONG_TAC AS c WITH (UPDLOCK, HOLDLOCK)
          ON c.MaCN = i.MaCN AND c.MaCongTac <> i.MaCongTac
         AND c.ChucVu = N'Quản lý chi nhánh'
         AND (c.DenLuc IS NULL OR i.TuLuc < c.DenLuc)
         AND (i.DenLuc IS NULL OR c.TuLuc < i.DenLuc)
        WHERE i.ChucVu = N'Quản lý chi nhánh'
    )
        THROW 51302, N'[NSBR05] Chi nhánh đã có quản lý trong khoảng này.', 1;

    -- Không được làm hở lịch sử khi sửa mốc, xóa dòng giữa hoặc đổi MaNV.
    IF EXISTS (
        SELECT 1 FROM (
            SELECT c.DenLuc, LEAD(c.TuLuc) OVER (PARTITION BY c.MaNV ORDER BY c.TuLuc) AS MocKe
            FROM dbo.LICH_SU_CONG_TAC AS c WITH (UPDLOCK, HOLDLOCK)
            JOIN (SELECT MaNV FROM inserted UNION SELECT MaNV FROM deleted) AS k ON k.MaNV = c.MaNV
        ) AS x
        WHERE x.MocKe IS NOT NULL AND (x.DenLuc IS NULL OR x.DenLuc <> x.MocKe)
    )
        THROW 51303, N'[NSBR03/04] Hai khoảng công tác liên tiếp phải nối nhau.', 1;

    -- Chỉ xét những lịch từng dùng khoảng cũ. Lịch hủy không giữ PT.
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        JOIN dbo.LICH_HEN_PT AS h WITH (UPDLOCK, HOLDLOCK)
          ON h.MaHLV = d.MaNV AND h.MaCN = d.MaCN
         AND d.TuLuc <= h.BatDau AND (d.DenLuc IS NULL OR h.KetThuc <= d.DenLuc)
        WHERE d.ChucVu = N'HLV' AND h.TrangThai <> N'Hủy'
          AND NOT EXISTS (
              SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS c WITH (HOLDLOCK)
              WHERE c.MaNV = h.MaHLV AND c.MaCN = h.MaCN AND c.ChucVu = N'HLV'
                AND c.TuLuc <= h.BatDau AND (c.DenLuc IS NULL OR h.KetThuc <= c.DenLuc)
                AND (h.TrangThai <> N'Đã hoàn thành' OR c.MaCongTac = h.MaCongTacSnapshot)
          )
    )
        THROW 51304, N'[NSBR04/07/12] Điều chuyển làm mất căn cứ công tác của lịch PT.', 1;

    -- Đồng bộ hồ sơ khi thay đổi có hiệu lực ngay. Phân quyền luôn xét lịch sử.
    DECLARE @Luc DATETIME2(0) = SYSDATETIME();
    UPDATE n SET ChucVu = c.ChucVu
    FROM dbo.NHAN_VIEN AS n
    JOIN (SELECT MaNV FROM inserted UNION SELECT MaNV FROM deleted) AS k ON k.MaNV = n.MaNV
    JOIN dbo.LICH_SU_CONG_TAC AS c ON c.MaNV = n.MaNV
    WHERE c.TuLuc <= @Luc AND (c.DenLuc IS NULL OR @Luc < c.DenLuc)
      AND c.ChucVu <> n.ChucVu;
END;
GO

CREATE OR ALTER TRIGGER dbo.TRG_LSL_HieuLuc
ON dbo.LICH_SU_LUONG
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.LICH_SU_LUONG AS l WITH (UPDLOCK, HOLDLOCK)
          ON l.MaNV = i.MaNV AND l.MaLuong <> i.MaLuong
         AND (l.DenLuc IS NULL OR i.TuLuc < l.DenLuc)
         AND (i.DenLuc IS NULL OR l.TuLuc < i.DenLuc)
    )
        THROW 51305, N'[NSBR06] Một nhân viên có hai khoảng lương chồng lấn.', 1;

    IF EXISTS (
        SELECT 1 FROM (
            SELECT l.DenLuc, LEAD(l.TuLuc) OVER (PARTITION BY l.MaNV ORDER BY l.TuLuc) AS MocKe
            FROM dbo.LICH_SU_LUONG AS l WITH (UPDLOCK, HOLDLOCK)
            JOIN (SELECT MaNV FROM inserted UNION SELECT MaNV FROM deleted) AS k ON k.MaNV = l.MaNV
        ) AS x
        WHERE x.MocKe IS NOT NULL AND (x.DenLuc IS NULL OR x.DenLuc <> x.MocKe)
    )
        THROW 51306, N'[NSBR06] Hai mức lương liên tiếp phải nối nhau.', 1;

    -- Đơn giá tính theo lúc bắt đầu tập, kể cả khi đổi lương giữa buổi.
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        JOIN dbo.LICH_HEN_PT AS h WITH (UPDLOCK, HOLDLOCK)
          ON h.MaHLV = d.MaNV AND h.TrangThai = N'Đã hoàn thành'
         AND d.TuLuc <= h.BatDau AND (d.DenLuc IS NULL OR h.BatDau < d.DenLuc)
        WHERE NOT EXISTS (
            SELECT 1 FROM dbo.LICH_SU_LUONG AS l WITH (HOLDLOCK)
            WHERE l.MaNV = h.MaHLV AND l.DonGiaHoaHongPT = h.DonGiaHoaHongSnapshot
              AND l.TuLuc <= h.BatDau AND (l.DenLuc IS NULL OR h.BatDau < l.DenLuc)
        )
    )
        THROW 51307, N'[NSBR12] Không được thay đổi đơn giá của buổi PT đã hoàn thành.', 1;
END;
GO

CREATE OR ALTER TRIGGER dbo.TRG_DVCN_HieuLuc
ON dbo.DICH_VU_CHI_NHANH
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.DICH_VU_CHI_NHANH AS v WITH (UPDLOCK, HOLDLOCK)
          ON v.MaCN = i.MaCN AND v.MaLoaiDV = i.MaLoaiDV AND v.MaCungCap <> i.MaCungCap
         AND (v.DenLuc IS NULL OR i.TuLuc < v.DenLuc)
         AND (i.DenLuc IS NULL OR v.TuLuc < i.DenLuc)
    )
        THROW 51308, N'[NSBR09] Các khoảng cung cấp cùng dịch vụ tại chi nhánh bị chồng lấn.', 1;

    -- Cho phép dừng rồi mở lại nếu không làm mất dịch vụ của buổi PT đã ghi nhận.
    IF EXISTS (
        SELECT 1
        FROM deleted AS d
        JOIN dbo.LOAI_DICH_VU AS t ON t.MaLoaiDV = d.MaLoaiDV
        JOIN dbo.LICH_HEN_PT AS h WITH (UPDLOCK, HOLDLOCK)
          ON h.MaCN = d.MaCN AND h.TrangThai <> N'Hủy'
         AND d.TuLuc <= h.BatDau AND (d.DenLuc IS NULL OR h.KetThuc <= d.DenLuc)
        WHERE t.TenLoaiDV LIKE N'%PT%'
          AND NOT EXISTS (
              SELECT 1 FROM dbo.DICH_VU_CHI_NHANH AS v WITH (HOLDLOCK)
              WHERE v.MaCN = h.MaCN AND v.MaLoaiDV = d.MaLoaiDV
                AND v.TuLuc <= h.BatDau AND (v.DenLuc IS NULL OR h.KetThuc <= v.DenLuc)
          )
    )
        THROW 51309, N'[NSBR07/09/12] Vẫn có lịch PT cần dịch vụ trong thời gian này.', 1;
END;
GO

-- Tuấn kiểm tra khi tạo lịch. Kiểm tra lại khi đổi lịch và đối chiếu số liệu
-- lúc chốt hoa hồng. Sửa nhận xét/điểm đánh giá không cần kiểm tra lại.
CREATE OR ALTER TRIGGER dbo.TRG_NS_LichPT_DoiLichVaChot
ON dbo.LICH_HEN_PT
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF NOT (UPDATE(MaHLV) OR UPDATE(MaCN) OR UPDATE(BatDau) OR UPDATE(KetThuc)
        OR UPDATE(TrangThai) OR UPDATE(MaCongTacSnapshot) OR UPDATE(DonGiaHoaHongSnapshot))
        RETURN;

    IF EXISTS (
        SELECT 1
        FROM inserted AS i
        JOIN dbo.CHI_NHANH AS cn WITH (HOLDLOCK) ON cn.MaCN = i.MaCN
        WHERE i.TrangThai <> N'Hủy' AND (
               (i.TrangThai = N'Đã đặt' AND (cn.TrangThai <> N'Hoạt động'
                OR CONVERT(DATE, i.BatDau) <> CONVERT(DATE, i.KetThuc)
                OR CONVERT(TIME(0), i.BatDau) < cn.GioMoCua OR CONVERT(TIME(0), i.KetThuc) > cn.GioDongCua))
            OR NOT EXISTS (
                SELECT 1 FROM dbo.LICH_SU_CONG_TAC AS c WITH (HOLDLOCK)
                WHERE c.MaNV = i.MaHLV AND c.MaCN = i.MaCN AND c.ChucVu = N'HLV'
                  AND c.TuLuc <= i.BatDau AND (c.DenLuc IS NULL OR i.KetThuc <= c.DenLuc)
                  AND (i.TrangThai <> N'Đã hoàn thành' OR c.MaCongTac = i.MaCongTacSnapshot)
            )
            OR NOT EXISTS (
                SELECT 1 FROM dbo.DICH_VU_CHI_NHANH AS v WITH (HOLDLOCK)
                JOIN dbo.LOAI_DICH_VU AS t ON t.MaLoaiDV = v.MaLoaiDV
                WHERE v.MaCN = i.MaCN AND t.TenLoaiDV LIKE N'%PT%'
                  AND v.TuLuc <= i.BatDau AND (v.DenLuc IS NULL OR i.KetThuc <= v.DenLuc)
            )
        )
    )
        THROW 51310, N'[NSBR07/08] Lịch PT không khớp công tác, dịch vụ hoặc giờ mở cửa.', 1;

    IF EXISTS (
        SELECT 1 FROM inserted AS i
        WHERE i.TrangThai = N'Đã hoàn thành' AND NOT EXISTS (
            SELECT 1 FROM dbo.LICH_SU_LUONG AS l WITH (HOLDLOCK)
            WHERE l.MaNV = i.MaHLV AND l.DonGiaHoaHongPT = i.DonGiaHoaHongSnapshot
              AND l.TuLuc <= i.BatDau AND (l.DenLuc IS NULL OR i.BatDau < l.DenLuc)
        )
    )
        THROW 51311, N'[NSBR06/12] Đơn giá chốt không khớp mức có hiệu lực lúc bắt đầu tập.', 1;
END;
GO

-- Chốt biên đầu/cuối của cả hai lịch sử sau giao dịch nhiều câu lệnh.
-- Trong 04, gọi EXEC dbo.usp_NS_KiemTraBaoPhu @MaNV trước COMMIT khi tiếp nhận,
-- điều chuyển, đổi lương hay nghỉ việc. Không kiểm tra biên cuối ngay sau UPDATE
-- đóng khoảng cũ vì INSERT mở khoảng mới chưa diễn ra ở thời điểm đó.
CREATE OR ALTER PROCEDURE dbo.usp_NS_KiemTraBaoPhu @MaNV VARCHAR(20)
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    DECLARE @Vao DATETIME2(0), @Nghi DATETIME2(0);
    SELECT @Vao = ThoiDiemVaoLam, @Nghi = ThoiDiemNghiViec
    FROM dbo.NHAN_VIEN WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaNV;

    IF @Vao IS NULL
        THROW 51312, N'[NSBR03] Không tìm thấy nhân viên cần kiểm tra.', 1;

    -- Một khoảng chưa kết thúc làm biên cuối là NULL. Chỉ đưa giá trị
    -- khác NULL vào MAX để không phát sinh cảnh báo khi kiểm tra ca đang mở.
    IF EXISTS (
        SELECT 1 FROM (
            SELECT MIN(TuLuc) AS Dau,
                   CASE WHEN MAX(CASE WHEN DenLuc IS NULL THEN 1 ELSE 0 END) = 0
                        THEN MAX(ISNULL(DenLuc, TuLuc)) END AS Cuoi
            FROM dbo.LICH_SU_CONG_TAC WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaNV
            UNION ALL
            SELECT MIN(TuLuc),
                   CASE WHEN MAX(CASE WHEN DenLuc IS NULL THEN 1 ELSE 0 END) = 0
                        THEN MAX(ISNULL(DenLuc, TuLuc)) END
            FROM dbo.LICH_SU_LUONG WITH (UPDLOCK, HOLDLOCK) WHERE MaNV = @MaNV
        ) AS x
        WHERE x.Dau IS NULL OR x.Dau <> @Vao OR x.Cuoi <> @Nghi
           OR (x.Cuoi IS NULL AND @Nghi IS NOT NULL) OR (x.Cuoi IS NOT NULL AND @Nghi IS NULL)
    )
        THROW 51313, N'[NSBR03/06] Lịch sử công tác và lương phải phủ đủ thời gian làm việc.', 1;
END;
GO

-- ============================================================================
-- [SLICE 4 - TAI: TRIGGERS HOA_DON, CT_HOA_DON, LOYALTY]
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 4.1. TRG_CT_HOA_DON_UpdateInvoiceTotal (HDBR02, HDBR03)
--  - Dong bo TongTien tu cac dong chi tiet khi hoa don con cho thanh toan.
--  - Khong cho sua dong chi tiet sau khi hoa don da duoc xu ly.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_CT_HOA_DON_UpdateInvoiceTotal
ON dbo.CT_HOA_DON
AFTER INSERT, UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    DECLARE @HoaDonAnhHuong TABLE (MaHD VARCHAR(20) NOT NULL PRIMARY KEY);
    INSERT INTO @HoaDonAnhHuong (MaHD)
    SELECT MaHD FROM inserted
    UNION
    SELECT MaHD FROM deleted;

    IF EXISTS (
        SELECT 1
        FROM @HoaDonAnhHuong a
        JOIN dbo.HOA_DON hd ON hd.MaHD = a.MaHD
        WHERE hd.TrangThai <> N'Chờ thanh toán'
    )
    BEGIN
        RAISERROR (N'[HDBR] Khong duoc sua dong chi tiet sau khi hoa don da duoc xu ly.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT d.MaHD
        FROM deleted d
        GROUP BY d.MaHD
        HAVING NOT EXISTS (SELECT 1 FROM dbo.CT_HOA_DON ct WHERE ct.MaHD = d.MaHD)
    )
    BEGIN
        RAISERROR (N'[HDBR] Khong duoc xoa dong chi tiet cuoi cung cua hoa don da tao.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    UPDATE hd
    SET hd.TongTien = COALESCE(t.TongTien, 0)
    FROM dbo.HOA_DON hd
    JOIN @HoaDonAnhHuong a ON a.MaHD = hd.MaHD
    OUTER APPLY (
        SELECT SUM(ct.ThanhTien) AS TongTien
        FROM dbo.CT_HOA_DON ct
        WHERE ct.MaHD = hd.MaHD
    ) t
    WHERE hd.TongTien <> COALESCE(t.TongTien, 0);
END;
GO

-- ----------------------------------------------------------------------------
-- 4.2. TRG_HOA_DON_UpdateLoyaltyAndRevenue (HV04, HV05, HDBR05)
--  - Cap nhat chi tieu thang va doanh thu ngay theo thay doi trang thai hoa don.
--  - Hoan tien dao nguoc dung mot lan phan chi tieu/doanh thu cua hoa don.
--  - Tinh lai hang theo cua so chinh xac [thoi diem hien tai - 12 thang,
--    thoi diem hien tai], doc HOA_DON de khop moc voi seed va validator.
-- ----------------------------------------------------------------------------
CREATE OR ALTER TRIGGER dbo.TRG_HOA_DON_UpdateLoyaltyAndRevenue
ON dbo.HOA_DON
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    IF CAST(SESSION_CONTEXT(N'IsBulkSeeding') AS INT) = 1 RETURN;

    -- HDBR01: nhan vien phai dang duoc phan cong tai chi nhanh tren hoa don
    -- vao thoi diem lap (LICH_SU_CONG_TAC.TuLuc/DenLuc la khoang [TuLuc, DenLuc)).
    IF OBJECT_ID(N'dbo.LICH_SU_CONG_TAC', N'U') IS NOT NULL
       AND EXISTS (
           SELECT 1
           FROM inserted i
           WHERE NOT EXISTS (
               SELECT 1
               FROM dbo.LICH_SU_CONG_TAC ls
               WHERE ls.MaCongTac = i.MaCongTacLap
                 AND ls.MaNV = i.MaNVLap
                 AND ls.MaCN = i.MaCN
                 AND ls.TuLuc <= i.NgayLap
                 AND (ls.DenLuc IS NULL OR i.NgayLap < ls.DenLuc)
           )
       )
    BEGIN
        RAISERROR (N'[HDBR01] Nhan vien khong cong tac tai chi nhanh nay vao NgayLap.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN dbo.HOI_VIEN hv ON hv.MaHV = i.MaHV
        WHERE i.NgayLap < CONVERT(DATETIME2(0), hv.NgayDangKy)
    )
    BEGIN
        RAISERROR (N'[HDBR] Ngay lap hoa don khong duoc truoc ngay hoi vien dang ky.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        LEFT JOIN deleted d ON d.MaHD = i.MaHD
        WHERE d.MaHD IS NULL AND i.TrangThai <> N'Chờ thanh toán'
    )
    BEGIN
        RAISERROR (N'[HDBR] Hoa don moi phai bat dau o trang thai Cho thanh toan.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaHD = i.MaHD
        WHERE (d.TrangThai = N'Chờ thanh toán' AND i.TrangThai NOT IN (N'Chờ thanh toán', N'Đã thanh toán', N'Đã hủy'))
           OR (d.TrangThai = N'Đã thanh toán' AND i.TrangThai NOT IN (N'Đã thanh toán', N'Đã hoàn tiền'))
           OR (d.TrangThai IN (N'Đã hủy', N'Đã hoàn tiền') AND i.TrangThai <> d.TrangThai)
    )
    BEGIN
        RAISERROR (N'[HDBR] Chuyen trang thai hoa don khong hop le.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        JOIN deleted d ON d.MaHD = i.MaHD
        WHERE d.TrangThai IN (N'Đã thanh toán', N'Đã hoàn tiền')
          AND (i.MaHV <> d.MaHV OR i.MaNVLap <> d.MaNVLap OR i.MaCN <> d.MaCN
               OR i.MaCongTacLap <> d.MaCongTacLap OR i.NgayLap <> d.NgayLap OR i.TongTien <> d.TongTien
               OR i.GiamGia <> d.GiamGia OR i.HinhThucThanhToan <> d.HinhThucThanhToan)
    )
    BEGIN
        RAISERROR (N'[HDBR] Khong duoc sua thong tin hoa don da thanh toan/hoan tien.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    IF EXISTS (
        SELECT 1
        FROM inserted i
        OUTER APPLY (
            SELECT COUNT_BIG(*) AS SoDong, SUM(ct.ThanhTien) AS TongChiTiet
            FROM dbo.CT_HOA_DON ct WHERE ct.MaHD = i.MaHD
        ) t
        WHERE (i.TrangThai <> N'Chờ thanh toán' OR t.SoDong > 0)
          AND (t.SoDong = 0 OR COALESCE(t.TongChiTiet, 0) <> i.TongTien)
    )
    BEGIN
        RAISERROR (N'[HDBR] Hoa don thanh toan phai co chi tiet va TongTien phai khop.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    DECLARE @ChiTieuDelta TABLE (
        MaHV VARCHAR(20) NOT NULL,
        NamThang CHAR(6) NOT NULL,
        SoTien DECIMAL(38, 2) NOT NULL,
        SoHoaDon INT NOT NULL,
        PRIMARY KEY (MaHV, NamThang)
    );
    INSERT INTO @ChiTieuDelta (MaHV, NamThang, SoTien, SoHoaDon)
    SELECT d.MaHV, CONVERT(CHAR(6), d.NgayLap, 112), SUM(d.SoTien), SUM(d.SoHoaDon)
    FROM (
        SELECT MaHV, NgayLap, -SoTienThucTra AS SoTien, -1 AS SoHoaDon
        FROM deleted WHERE TrangThai = N'Đã thanh toán'
        UNION ALL
        SELECT MaHV, NgayLap, SoTienThucTra, 1
        FROM inserted WHERE TrangThai = N'Đã thanh toán'
    ) d
    GROUP BY d.MaHV, CONVERT(CHAR(6), d.NgayLap, 112)
    HAVING SUM(d.SoTien) <> 0 OR SUM(d.SoHoaDon) <> 0;

    DECLARE @DoanhThuDelta TABLE (
        Ngay DATE NOT NULL,
        MaCN VARCHAR(20) NOT NULL,
        SoHoaDon INT NOT NULL,
        TongTienHang DECIMAL(38, 2) NOT NULL,
        TongGiamGia DECIMAL(38, 2) NOT NULL,
        PRIMARY KEY (Ngay, MaCN)
    );
    INSERT INTO @DoanhThuDelta (Ngay, MaCN, SoHoaDon, TongTienHang, TongGiamGia)
    SELECT d.Ngay, d.MaCN, SUM(d.SoHoaDon), SUM(d.TongTienHang), SUM(d.TongGiamGia)
    FROM (
        SELECT CAST(NgayLap AS DATE) AS Ngay, MaCN, -1 AS SoHoaDon,
               -TongTien AS TongTienHang, -GiamGia AS TongGiamGia
        FROM deleted WHERE TrangThai = N'Đã thanh toán'
        UNION ALL
        SELECT CAST(NgayLap AS DATE), MaCN, 1, TongTien, GiamGia
        FROM inserted WHERE TrangThai = N'Đã thanh toán'
    ) d
    GROUP BY d.Ngay, d.MaCN
    HAVING SUM(d.SoHoaDon) <> 0 OR SUM(d.TongTienHang) <> 0 OR SUM(d.TongGiamGia) <> 0;

    IF EXISTS (
        SELECT 1 FROM @ChiTieuDelta d
        WHERE (d.SoTien < 0 OR d.SoHoaDon < 0) AND NOT EXISTS (
            SELECT 1 FROM dbo.CHI_TIEU_THANG_HOI_VIEN s WITH (UPDLOCK, HOLDLOCK)
            WHERE s.MaHV = d.MaHV AND s.NamThang = d.NamThang
        )
    )
    BEGIN
        RAISERROR (N'[HDBR] Thieu dong chi tieu thang de tru giao dich cu.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    UPDATE s WITH (UPDLOCK, SERIALIZABLE)
    SET s.TongChiTieuThang = s.TongChiTieuThang + d.SoTien,
        s.SoHoaDonHopLe = s.SoHoaDonHopLe + d.SoHoaDon
    FROM dbo.CHI_TIEU_THANG_HOI_VIEN s
    JOIN @ChiTieuDelta d ON d.MaHV = s.MaHV AND d.NamThang = s.NamThang;

    INSERT INTO dbo.CHI_TIEU_THANG_HOI_VIEN
        (MaHV, NamThang, TongChiTieuThang, SoHoaDonHopLe)
    SELECT d.MaHV, d.NamThang, d.SoTien, d.SoHoaDon
    FROM @ChiTieuDelta d
    WHERE d.SoHoaDon > 0 AND NOT EXISTS (
        SELECT 1 FROM dbo.CHI_TIEU_THANG_HOI_VIEN s WITH (UPDLOCK, HOLDLOCK)
        WHERE s.MaHV = d.MaHV AND s.NamThang = d.NamThang
    );

    IF EXISTS (
        SELECT 1 FROM @DoanhThuDelta d
        WHERE d.SoHoaDon < 0 AND NOT EXISTS (
            SELECT 1 FROM dbo.THONG_KE_DOANH_THU_NGAY s WITH (UPDLOCK, HOLDLOCK)
            WHERE s.Ngay = d.Ngay AND s.MaCN = d.MaCN
        )
    )
    BEGIN
        RAISERROR (N'[HDBR] Thieu dong doanh thu ngay de tru giao dich cu.', 16, 1);
        ROLLBACK TRANSACTION;
        RETURN;
    END;

    UPDATE s WITH (UPDLOCK, SERIALIZABLE)
    SET s.SoHoaDonThanhToan = s.SoHoaDonThanhToan + d.SoHoaDon,
        s.TongTienHang = s.TongTienHang + d.TongTienHang,
        s.TongGiamGia = s.TongGiamGia + d.TongGiamGia
    FROM dbo.THONG_KE_DOANH_THU_NGAY s
    JOIN @DoanhThuDelta d ON d.Ngay = s.Ngay AND d.MaCN = s.MaCN;

    INSERT INTO dbo.THONG_KE_DOANH_THU_NGAY (Ngay, MaCN, SoHoaDonThanhToan, TongTienHang, TongGiamGia)
    SELECT d.Ngay, d.MaCN, d.SoHoaDon, d.TongTienHang, d.TongGiamGia
    FROM @DoanhThuDelta d
    WHERE d.SoHoaDon > 0 AND NOT EXISTS (
        SELECT 1 FROM dbo.THONG_KE_DOANH_THU_NGAY s WITH (UPDLOCK, HOLDLOCK)
        WHERE s.Ngay = d.Ngay AND s.MaCN = d.MaCN
    );

    IF OBJECT_ID(N'dbo.HOI_VIEN', N'U') IS NOT NULL
    BEGIN
        DECLARE @DiemDelta TABLE (MaHV VARCHAR(20) NOT NULL PRIMARY KEY, Diem BIGINT NOT NULL);
        INSERT INTO @DiemDelta (MaHV, Diem)
        SELECT d.MaHV, SUM(d.Diem)
        FROM (
            SELECT MaHV, -CONVERT(BIGINT, FLOOR(SoTienThucTra / 100000.0)) AS Diem
            FROM deleted WHERE TrangThai = N'Đã thanh toán'
            UNION ALL
            SELECT MaHV, CONVERT(BIGINT, FLOOR(SoTienThucTra / 100000.0))
            FROM inserted WHERE TrangThai = N'Đã thanh toán'
        ) d
        GROUP BY d.MaHV
        HAVING SUM(d.Diem) <> 0;

        UPDATE hv
        SET hv.DiemLoyalty = hv.DiemLoyalty + d.Diem
        FROM dbo.HOI_VIEN hv
        JOIN @DiemDelta d ON d.MaHV = hv.MaHV;

        IF OBJECT_ID(N'dbo.LICH_SU_DIEM_HANG', N'U') IS NOT NULL
        BEGIN
            INSERT dbo.LICH_SU_DIEM_HANG (MaHV, MaHD, LoaiSuKien, DiemThayDoi, TienThayDoi)
            SELECT i.MaHV, i.MaHD, 'PAYMENT',
                   CONVERT(INT, FLOOR(i.SoTienThucTra / 100000.0)), i.SoTienThucTra
            FROM inserted i
            LEFT JOIN deleted d ON d.MaHD = i.MaHD
            WHERE i.TrangThai = N'Đã thanh toán'
              AND (d.MaHD IS NULL OR d.TrangThai <> N'Đã thanh toán')
              AND NOT EXISTS (
                  SELECT 1 FROM dbo.LICH_SU_DIEM_HANG h WITH (UPDLOCK, HOLDLOCK)
                  WHERE h.MaHD = i.MaHD AND h.LoaiSuKien = 'PAYMENT'
              );

            INSERT dbo.LICH_SU_DIEM_HANG (MaHV, MaHD, LoaiSuKien, DiemThayDoi, TienThayDoi)
            SELECT i.MaHV, i.MaHD, 'REFUND',
                   -CONVERT(INT, FLOOR(d.SoTienThucTra / 100000.0)), d.SoTienThucTra
            FROM inserted i
            JOIN deleted d ON d.MaHD = i.MaHD
            WHERE d.TrangThai = N'Đã thanh toán'
              AND i.TrangThai = N'Đã hoàn tiền'
              AND NOT EXISTS (
                  SELECT 1 FROM dbo.LICH_SU_DIEM_HANG h WITH (UPDLOCK, HOLDLOCK)
                  WHERE h.MaHD = i.MaHD AND h.LoaiSuKien = 'REFUND'
              );
        END;

        IF OBJECT_ID(N'dbo.HANG_HOI_VIEN', N'U') IS NOT NULL
        BEGIN
            DECLARE @LucTinh DATETIME2(0) = SYSDATETIME();
            DECLARE @Moc12Thang DATETIME2(0) = DATEADD(MONTH, -12, @LucTinh);

            ;WITH HoiVienAnhHuong AS (
                SELECT DISTINCT MaHV FROM @ChiTieuDelta
            ), ChiTieu12Thang AS (
                SELECT a.MaHV,
                       COALESCE(SUM(hd.SoTienThucTra), 0) AS TongChiTieu
                FROM HoiVienAnhHuong a
                LEFT JOIN dbo.HOA_DON hd
                  ON hd.MaHV = a.MaHV
                 AND hd.TrangThai = N'Đã thanh toán'
                 AND hd.NgayLap >= @Moc12Thang
                 AND hd.NgayLap <= @LucTinh
                GROUP BY a.MaHV
            )
            UPDATE hv
            SET hv.ChiTieu12ThangHienTai = c.TongChiTieu,
                hv.MaHang = hang.MaHang
            FROM dbo.HOI_VIEN hv
            JOIN ChiTieu12Thang c ON c.MaHV = hv.MaHV
            CROSS APPLY (
                SELECT TOP (1) h.MaHang
                FROM dbo.HANG_HOI_VIEN h
                WHERE h.NguongChiTieu <= c.TongChiTieu
                ORDER BY h.NguongChiTieu DESC
            ) hang
            WHERE hv.ChiTieu12ThangHienTai <> c.TongChiTieu
               OR hv.MaHang <> hang.MaHang;
        END;
    END;
END;
GO
