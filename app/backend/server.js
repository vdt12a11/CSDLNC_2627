import 'dotenv/config';
import cors from 'cors';
import express from 'express';
import { closePools, initPools } from './config/db.js';
import { attachDbMode } from './middleware/dbMode.middleware.js';
import { errorMiddleware, notFoundMiddleware } from './middleware/error.middleware.js';
import { attachDemoRole } from './middleware/role.middleware.js';
import bookingRoutes from './routes/booking.routes.js';
import checkinRoutes from './routes/checkin.routes.js';
import healthRoutes from './routes/health.routes.js';
import hrRoutes from './routes/hr.routes.js';
import inventoryRoutes from './routes/inventory.routes.js';
import invoiceRoutes from './routes/invoice.routes.js';
import membersRoutes from './routes/members.routes.js';
import revenueRoutes from './routes/revenue.routes.js';

const app = express();
const PORT = Number(process.env.PORT || 5000);
const CORS_ORIGIN = process.env.CORS_ORIGIN || 'http://localhost:5173';

app.use(
  cors({
    origin: CORS_ORIGIN.split(',').map((s) => s.trim()),
    methods: ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'x-db-mode', 'x-demo-role'],
  })
);
app.use(express.json({ limit: '2mb' }));

// Global middlewares: gắn req.dbMode ('old'|'new') & req.demoRole (5 SQL Roles)
app.use('/api', attachDbMode, attachDemoRole);

// [CHUNG-03] Health check 2 DB Pool & Metadata 5 Roles
app.use('/api', healthRoutes);

// [TÙNG-05] Lát cắt 1: /api/checkin/* & /api/reports/occupancy*
app.use('/api', checkinRoutes);

// [TUẤN-05] Lát cắt 2: /api/pt/* & /api/inventory/*
app.use('/api/pt', bookingRoutes);
app.use('/api/inventory', inventoryRoutes);

// [HIẾU-05] Lát cắt 3: /api/members/*, /api/staff/* & /api/reports/pt-commission
app.use('/api/members', membersRoutes);
app.use('/api', hrRoutes);

// [TÀI-05] Lát cắt 4: /api/invoices/* & /api/reports/revenue, top-packages, tier-distribution
app.use('/api/invoices', invoiceRoutes);
app.use('/api/reports', revenueRoutes);

// Chuẩn hóa 404 & SQL Error thành { success, data, message, dbMode, executionTimeMs }
app.use(notFoundMiddleware);
app.use(errorMiddleware);

async function bootstrap() {
  try {
    const info = await initPools();
    console.log(
      `[FitLifeHub DB] Đã kết nối 2 Pool (${info.authMode.toUpperCase()}): DB_OLD=${info.oldDatabase} | DB_NEW=${info.newDatabase}`
    );

    const server = app.listen(PORT, () => {
      console.log(`[FitLifeHub API] Đang lắng nghe tại http://localhost:${PORT}`);
      console.log(`  -> Health OLD: http://localhost:${PORT}/api/health?mode=old`);
      console.log(`  -> Health NEW: http://localhost:${PORT}/api/health?mode=new`);
    });

    const shutdown = async (signal) => {
      console.log(`\n[FitLifeHub API] Nhận tín hiệu ${signal}, đang đóng 2 DB Pool...`);
      server.close(async () => {
        await closePools();
        process.exit(0);
      });
    };

    process.on('SIGINT', () => shutdown('SIGINT'));
    process.on('SIGTERM', () => shutdown('SIGTERM'));
  } catch (err) {
    console.error('[FitLifeHub API] Lỗi khởi động (không kết nối được SQL Server):', err.message);
    process.exit(1);
  }
}

bootstrap();
