-- Chạy riêng sau 04 bằng tài khoản triển khai có quyền tạo SQL Server Agent job.
-- Tên theo CSDL để bản thử và bản tích hợp có lịch độc lập.
USE msdb;
GO
SET NOCOUNT ON;
SET XACT_ABORT ON;

DECLARE @CSDL sysname = N'FitLifeHub_Physical_New';
DECLARE @TenJob sysname = @CSDL + N'_XetHang_0005';
DECLARE @Lenh nvarchar(100) = N'EXEC dbo.usp_XetLaiHangHoiVienHangNgay;';
DECLARE @JobId uniqueidentifier, @HomNay int = CONVERT(int, CONVERT(char(8), GETDATE(), 112));

IF OBJECT_ID(QUOTENAME(@CSDL) + N'.dbo.usp_XetLaiHangHoiVienHangNgay', N'P') IS NULL
    THROW 51532, N'Cần cài thủ tục xét hạng trên CSDL đích trước khi tạo job.', 1;

BEGIN TRY
    BEGIN TRANSACTION;
    SELECT @JobId = job_id FROM dbo.sysjobs WITH (UPDLOCK, HOLDLOCK) WHERE name = @TenJob;

    -- Dùng lại job cũ nếu nó đã trỏ đúng CSDL. Không đổi lịch của Lab hay CSDL khác.
    IF @JobId IS NULL
        SELECT @JobId = j.job_id, @TenJob = j.name
        FROM dbo.sysjobs j JOIN dbo.sysjobsteps b ON b.job_id = j.job_id
        WHERE j.name = N'FitLifeHub_XetHang_0005' AND b.database_name = @CSDL
          AND b.command = @Lenh;

    IF @JobId IS NULL
    BEGIN
        EXEC dbo.sp_add_job @job_name = @TenJob, @enabled = 1, @job_id = @JobId OUTPUT;
        EXEC dbo.sp_add_jobstep @job_id = @JobId, @step_name = N'XetLaiHangHoiVien',
            @subsystem = N'TSQL', @database_name = @CSDL, @command = @Lenh,
            @retry_attempts = 2, @retry_interval = 1;
        EXEC dbo.sp_add_jobschedule @job_id = @JobId, @name = @TenJob, @enabled = 1,
            @freq_type = 4, @freq_interval = 1, @freq_subday_type = 1,
            @active_start_time = 500, @active_start_date = @HomNay;
        EXEC dbo.sp_add_jobserver @job_id = @JobId, @server_name = N'(LOCAL)';
    END;

    -- Kiểm tra cả bước thực thi, máy chủ, trạng thái bật và lịch hiệu lực.
    IF NOT EXISTS (
        SELECT 1
        FROM dbo.sysjobs j
        JOIN dbo.sysjobservers srv ON srv.job_id = j.job_id AND srv.server_id = 0
        JOIN dbo.sysjobsteps b ON b.job_id = j.job_id AND b.step_id = j.start_step_id
        JOIN dbo.sysjobschedules js ON js.job_id = j.job_id
        JOIN dbo.sysschedules l ON l.schedule_id = js.schedule_id
        WHERE j.job_id = @JobId AND j.enabled = 1 AND b.database_name = @CSDL
          AND b.subsystem = N'TSQL' AND b.command = @Lenh AND l.enabled = 1
          AND l.freq_type = 4 AND l.freq_interval = 1 AND l.freq_subday_type = 1
          AND l.active_start_time = 500 AND @HomNay BETWEEN l.active_start_date AND l.active_end_date
    ) OR (SELECT COUNT(*) FROM dbo.sysjobschedules WHERE job_id = @JobId) <> 1
        THROW 51533, N'Kiểm tra job và lịch 00:05 trong SQL Server Agent. Cấu hình hiện có không khớp.', 1;

    COMMIT TRANSACTION;
    SELECT @TenJob AS Job, @CSDL AS CSDL, @Lenh AS Lenh, N'00:05:00' AS GioChayMoiNgay,
           j.enabled AS JobBat, l.enabled AS LichBat
    FROM dbo.sysjobs j
    JOIN dbo.sysjobschedules js ON js.job_id = j.job_id
    JOIN dbo.sysschedules l ON l.schedule_id = js.schedule_id
    WHERE j.job_id = @JobId;
END TRY
BEGIN CATCH
    IF XACT_STATE() <> 0 ROLLBACK TRANSACTION;
    THROW;
END CATCH;
