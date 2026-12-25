-- Chỉ chạy trên bản thử tích hợp. Chạy toàn bộ bằng F5 trong cửa sổ riêng.
-- Cả ca đúng và ca lỗi đều hoàn tác dữ liệu. IDENTITY có thể tăng sau khi rollback.
SET NOCOUNT ON;
SET XACT_ABORT ON;
SET QUOTED_IDENTIFIER ON;
SET ARITHABORT ON;
SET NUMERIC_ROUNDABORT OFF;
IF @@TRANCOUNT<>0 THROW 51600,N'Mở cửa sổ SSMS mới để không ảnh hưởng giao dịch khác.',1;
IF SYSDATETIME()<'20260701' THROW 51601,N'Đồng hồ máy chủ phải qua tháng 6/2026 để chốt lịch.',1;
IF TRY_CONVERT(int,SESSION_CONTEXT(N'IsBulkSeeding'))=1 THROW 51602,N'Không chạy test trong phiên nạp dữ liệu.',1;

DECLARE @T datetime2(0)='2026-06-16T00:00:00', @Tu datetime2(0)='2026-01-01',
        @NgayMai date=DATEADD(DAY,2,CONVERT(date,SYSDATETIME())), @ChoLoi bit=0;
DECLARE @Hen datetime2(0)=DATEADD(HOUR,9,CONVERT(datetime2(0),@NgayMai));
BEGIN TRY
    BEGIN TRANSACTION;
    -- Mã riêng tránh lẫn với các lịch khác của NV0001. Chỉ cần schema và trigger tích hợp.
    INSERT dbo.CHI_NHANH (MaCN,TenCN,DiaChi,SDT,GioMoCua,GioDongCua,SucChuaToiDa)
    VALUES ('H3_A',N'A thử',N'Địa chỉ A','0000000301','05:00','22:00',100),
           ('H3_B',N'B thử',N'Địa chỉ B','0000000302','05:00','22:00',100);
    INSERT dbo.LOAI_DICH_VU (MaLoaiDV,TenLoaiDV) VALUES ('H3_DV',N'PT thử HIEU-03');
    INSERT dbo.DICH_VU_CHI_NHANH (MaCungCap,MaCN,MaLoaiDV,TuLuc)
    VALUES ('H3_CCA','H3_A','H3_DV',@Tu),('H3_CCB','H3_B','H3_DV',@Tu);
    INSERT dbo.NHAN_VIEN (MaNV,HoTen,SDT,ChucVu,ThoiDiemVaoLam)
    VALUES ('H3_PT',N'HLV kiểm thử','0000000303',N'HLV',@Tu),
           ('H3_LT',N'Lễ tân kiểm thử','0000000304',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_CONG_TAC (MaCongTac,MaNV,MaCN,ChucVu,TuLuc)
    VALUES ('H3_CTA','H3_PT','H3_A',N'HLV',@Tu),('H3_CTLT','H3_LT','H3_A',N'Lễ tân',@Tu);
    INSERT dbo.LICH_SU_LUONG (MaLuong,MaNV,TuLuc,DenLuc,LuongCoBan,DonGiaHoaHongPT)
    VALUES ('H3_L1','H3_PT',@Tu,'20260620',9000000,90000),
           ('H3_L2','H3_PT','20260620',NULL,9000000,100000),
           ('H3_L3','H3_LT',@Tu,NULL,8000000,0);
    INSERT dbo.HOI_VIEN (MaHV,HoTen,SDT,CCCD,NgayDangKy)
    VALUES ('H3_HV',N'Hội viên kiểm thử','0000000305','H3_CCCD_01','20260101');
    INSERT dbo.GOI_DICH_VU (MaGoi,TenGoi,MaLoaiDV,SoBuoiPT,Gia)
    VALUES ('H3_GOI',N'Gói PT thử', 'H3_DV',25,5000000);
    INSERT dbo.HOA_DON (MaHD,MaHV,MaNVLap,MaCN,MaCongTacLap,NgayLap,HinhThucThanhToan)
    VALUES ('H3_HD','H3_HV','H3_LT','H3_A','H3_CTLT','20260501',N'Tiền mặt');
    INSERT dbo.CT_HOA_DON (MaHD,MaCTHD,MaGoi,SoLuong,DonGiaBan) VALUES ('H3_HD',1,'H3_GOI',1,5000000);
    UPDATE dbo.HOA_DON SET TrangThai=N'Đã thanh toán' WHERE MaHD='H3_HD';
    INSERT dbo.DANG_KY_GOI (MaDK,MaHV,MaGoi,MaLoaiDV,MaHD,MaCTHD,NgayBatDau,NgayKetThuc,SoBuoiPTConLai)
    VALUES ('H3_DK','H3_HV','H3_GOI','H3_DV','H3_HD',1,'20260501',@NgayMai,25);

    -- Đặt rồi chốt 10 buổi A trước khi điều chuyển, 12 buổi B sau khi điều chuyển.
    -- Đơn giá kỳ vọng được ấn định độc lập với truy vấn đối chiếu lịch sử.
    DECLARE @GiaiDoan int=1,@MaCT varchar(20)='H3_CTA',@CN varchar(20)='H3_A';
    WHILE @GiaiDoan<=2
    BEGIN
        IF @GiaiDoan=2
        BEGIN
            EXEC dbo.usp_DieuChuyenNhanSu 'H3_PT','H3_B',N'HLV',@T,N'Kiểm thử VĐ5';
            SET @CN='H3_B';
            SET @MaCT=(SELECT MaCongTac FROM dbo.LICH_SU_CONG_TAC
                       WHERE MaNV='H3_PT' AND MaCN='H3_B' AND TuLuc=@T AND DenLuc IS NULL);
            IF @MaCT IS NULL OR NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC
                WHERE MaCongTac='H3_CTA' AND DenLuc=@T)
                THROW 51603,N'Hai khoảng công tác chưa nối đúng mốc.',1;
        END;
        INSERT dbo.LICH_HEN_PT (MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc,TrangThai,NgayTao)
        SELECT 'H3_HV','H3_PT',@CN,'H3_DK',b.Tu,DATEADD(HOUR,1,b.Tu),N'Đã đặt',DATEADD(HOUR,-2,b.Tu)
        FROM (VALUES (1),(2),(3),(4),(5),(6),(7),(8),(9),(15),
                     (16),(17),(18),(19),(20),(21),(22),(23),(24),(25),(26),(30)) ds(Ngay)
        CROSS APPLY (VALUES (DATEADD(DAY,ds.Ngay-1,CONVERT(datetime2(0),'2026-06-01T09:00:00')))) b(Tu)
        WHERE (@GiaiDoan=1 AND ds.Ngay<=15) OR (@GiaiDoan=2 AND ds.Ngay>=16);
        UPDATE dbo.LICH_HEN_PT
        SET TrangThai=N'Đã hoàn thành',MaCongTacSnapshot=@MaCT,
            DonGiaHoaHongSnapshot=CASE WHEN BatDau<'20260620' THEN 90000 ELSE 100000 END,
            DiemDanhGia=CASE WHEN BatDau<'20260620' THEN 4 ELSE 5 END
        WHERE MaHLV='H3_PT' AND MaCN=@CN AND TrangThai=N'Đã đặt';
        SET @GiaiDoan+=1;
    END;
    -- Một lịch chưa chốt trong cùng tháng phải bị loại dù thuộc đúng HLV và CN.
    INSERT dbo.LICH_HEN_PT (MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc,NgayTao)
    VALUES ('H3_HV','H3_PT','H3_B','H3_DK','2026-06-28T09:00:00','2026-06-28T10:00:00','20260627');

    SELECT MaNV,MaCongTac,MaCN,TuLuc,DenLuc,ChucVu,LyDo FROM dbo.LICH_SU_CONG_TAC
    WHERE MaNV='H3_PT' ORDER BY TuLuc;

    -- Mỗi lịch phải khớp đúng một công tác và một lương, kể cả khi tổng tình cờ bằng nhau.
    DECLARE @ChiTiet TABLE (MaLich bigint,MaCN varchar(20),DonGia decimal(18,2),SoKhop bigint,Sai int);
    INSERT @ChiTiet
    SELECT h.MaLich,MIN(c.MaCN),MIN(l.DonGiaHoaHongPT),COUNT_BIG(*),
           MAX(CASE WHEN c.MaCongTac=h.MaCongTacSnapshot AND c.MaCN=h.MaCN
                     AND l.DonGiaHoaHongPT=h.DonGiaHoaHongSnapshot THEN 0 ELSE 1 END)
    FROM dbo.LICH_HEN_PT h
    LEFT JOIN dbo.LICH_SU_CONG_TAC c ON c.MaNV=h.MaHLV AND c.ChucVu=N'HLV'
      AND c.TuLuc<=h.BatDau AND (c.DenLuc IS NULL OR h.KetThuc<=c.DenLuc)
    LEFT JOIN dbo.LICH_SU_LUONG l ON l.MaNV=h.MaHLV
      AND l.TuLuc<=h.BatDau AND (l.DenLuc IS NULL OR h.BatDau<l.DenLuc)
    WHERE h.MaHLV='H3_PT' AND h.TrangThai=N'Đã hoàn thành'
      AND h.BatDau>='20260601' AND h.BatDau<'20260701'
    GROUP BY h.MaLich;
    IF (SELECT COUNT(*) FROM @ChiTiet)<>22 OR EXISTS (SELECT 1 FROM @ChiTiet WHERE SoKhop<>1 OR Sai<>0)
        THROW 51604,N'Có lịch thiếu, trùng hoặc sai snapshot.',1;

    DECLARE @BaoCao TABLE (MaHLV varchar(20),MaCN varchar(20),SoBuoi bigint,HoaHong decimal(38,2),
                          SoDanhGia bigint,DiemTB decimal(38,6));
    INSERT @BaoCao EXEC dbo.usp_TinhHoaHongVaHieuSuatPT 6,2026,NULL;
    DECLARE @DoiChieu TABLE (MaCN varchar(20),BuoiMau int,TienMau decimal(18,2),
                            BuoiSnap bigint,TienSnap decimal(38,2),BuoiGoc bigint,TienGoc decimal(38,2));
    INSERT @DoiChieu
    SELECT e.MaCN,e.SoBuoi,e.Tien,s.SoBuoi,s.HoaHong,r.SoBuoi,r.Tien
    FROM (VALUES ('H3_A',10,900000),('H3_B',12,1160000)) e(MaCN,SoBuoi,Tien)
    LEFT JOIN @BaoCao s ON s.MaHLV='H3_PT' AND s.MaCN=e.MaCN
    LEFT JOIN (SELECT MaCN,COUNT_BIG(*) SoBuoi,SUM(DonGia) Tien FROM @ChiTiet GROUP BY MaCN) r
      ON r.MaCN=e.MaCN;
    SELECT 'H3_PT' AS MaHLV,*,TienSnap-TienGoc AS ChenhLech FROM @DoiChieu ORDER BY MaCN;
    IF (SELECT COUNT(*) FROM @BaoCao WHERE MaHLV='H3_PT')<>2
       OR EXISTS (SELECT 1 FROM @DoiChieu WHERE BuoiSnap IS NULL OR BuoiGoc IS NULL
         OR TienSnap IS NULL OR TienGoc IS NULL OR BuoiMau<>BuoiSnap OR BuoiMau<>BuoiGoc
         OR TienMau<>TienSnap OR TienMau<>TienGoc)
        THROW 51605,N'Kết quả không phải hai nhóm 10 và 12 buổi với tổng tiền đúng.',1;
    DELETE FROM @BaoCao;
    INSERT @BaoCao EXEC dbo.usp_TinhHoaHongVaHieuSuatPT 6,2026,'H3_B';
    IF (SELECT COUNT(*) FROM @BaoCao)<>1 OR NOT EXISTS
       (SELECT 1 FROM @BaoCao WHERE MaHLV='H3_PT' AND MaCN='H3_B' AND SoBuoi=12 AND HoaHong=1160000)
        THROW 51606,N'Lọc riêng B không đúng.',1;

    -- Kiểm tra thay đổi chức vụ thực sự, dùng nhân viên phụ sau thời điểm lập hóa đơn.
    EXEC dbo.usp_DieuChuyenNhanSu 'H3_LT','H3_A',N'Nhân viên bán hàng',@T,N'Thử đồng bộ chức vụ';
    IF NOT EXISTS (SELECT 1 FROM dbo.NHAN_VIEN WHERE MaNV='H3_LT' AND ChucVu=N'Nhân viên bán hàng')
        THROW 51607,N'Chưa đồng bộ chức vụ có hiệu lực.',1;

    -- Hẹn đổi chức vụ, chạy đúng thủ tục của Agent trước và sau mốc.
    DECLARE @DenHan datetime2(0) = DATEADD(SECOND, 5, SYSDATETIME());
    EXEC dbo.usp_DieuChuyenNhanSu 'H3_LT','H3_A',N'Lễ tân',@DenHan,N'Đổi chức vụ đến hạn';
    EXEC dbo.usp_DongBoChucVuDenHan;
    IF NOT EXISTS (SELECT 1 FROM dbo.NHAN_VIEN WHERE MaNV='H3_LT' AND ChucVu=N'Nhân viên bán hàng')
        OR NOT EXISTS (SELECT 1 FROM dbo.LICH_SU_CONG_TAC
                       WHERE MaNV='H3_LT' AND TuLuc=@DenHan AND ChucVu=N'Lễ tân' AND DenLuc IS NULL)
        THROW 51609,N'Chức vụ đổi trước hạn hoặc thiếu khoảng công tác mới.',1;

    WHILE SYSDATETIME() < @DenHan
        WAITFOR DELAY '00:00:01';
    EXEC dbo.usp_DongBoChucVuDenHan;
    IF NOT EXISTS (SELECT 1 FROM dbo.NHAN_VIEN WHERE MaNV='H3_LT' AND ChucVu=N'Lễ tân')
        THROW 51610,N'Chưa cập nhật chức vụ đến hạn.',1;
    DECLARE @DongBo TABLE (SoHoSoDongBo int, LucDongBo datetime2(0));
    INSERT @DongBo EXEC dbo.usp_DongBoChucVuDenHan;
    IF NOT EXISTS (SELECT 1 FROM @DongBo WHERE SoHoSoDongBo=0)
        THROW 51611,N'Chạy lại đã sửa hồ sơ vừa đồng bộ.',1;
    SELECT N'PASS' AS ChucVuDenHan, @DenHan AS ThoiDiemHieuLuc;

    -- Lịch hủy không ngăn chuyển. Lịch còn đặt ở A sau đó phải chặn chuyển về B.
    INSERT dbo.LICH_HEN_PT (MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc)
    VALUES ('H3_HV','H3_PT','H3_B','H3_DK',@Hen,DATEADD(HOUR,1,@Hen));
    UPDATE dbo.LICH_HEN_PT SET TrangThai=N'Hủy' WHERE MaHLV='H3_PT' AND BatDau=@Hen;
    EXEC dbo.usp_DieuChuyenNhanSu 'H3_PT','H3_A',N'HLV',@Hen,N'Lịch đã hủy';
    INSERT dbo.LICH_HEN_PT (MaHV,MaHLV,MaCN,MaDK,BatDau,KetThuc)
    VALUES ('H3_HV','H3_PT','H3_A','H3_DK',DATEADD(HOUR,2,@Hen),DATEADD(HOUR,3,@Hen));
    DECLARE @CatQua datetime2(0)=DATEADD(MINUTE,150,@Hen);
    SET @ChoLoi=1;
    EXEC dbo.usp_DieuChuyenNhanSu 'H3_PT','H3_B',N'HLV',@CatQua,N'Phải bị từ chối';
    THROW 51608,N'Lịch vắt qua mốc nhưng không bị chặn.',1;
END TRY
BEGIN CATCH
    DECLARE @Loi int=ERROR_NUMBER(), @BaoLoi nvarchar(2048)=ERROR_MESSAGE();
    IF XACT_STATE()<>0 ROLLBACK TRANSACTION;
    IF @ChoLoi=0 OR @Loi<>51504 THROW;
    SELECT N'PASS' AS DoiChieu22Buoi,2060000 AS TongTienMau,@Loi AS LoiMongDoi,
           @BaoLoi AS NSBR04,@@TRANCOUNT AS SoGiaoDichConMo;
END CATCH;
