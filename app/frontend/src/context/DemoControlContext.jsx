import { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { ROLE_PROFILES } from '../constants/portals';
import { fetchFitLifeApi } from '../services/apiClient';

const DemoControlContext = createContext(null);

export function DemoControlProvider({ children }) {
  const [dbMode, setDbModeState] = useState('new'); // 'new' (Physical) | 'old' (BCNF)
  const [roleKey, setRoleKeyState] = useState('Role_GiamDoc');
  const [activeBranchId, setActiveBranchId] = useState('CN01');
  const [branches, setBranches] = useState([
    { MaCN: 'CN01', TenCN: 'FitLife Quận 1', TrangThai: 'Hoạt động' },
  ]);

  const [healthState, setHealthState] = useState({
    loading: false,
    online: false,
    databaseName: 'FitLifeHub_Physical_New',
    userTableCount: null,
    storedProcCount: null,
    nonClusteredIndexCount: null,
    executionTimeMs: null,
  });

  const [lastMetric, setLastMetric] = useState(null);
  const [metricHistory, setMetricHistory] = useState([]);
  const [toasts, setToasts] = useState([]);
  const [memberBanner, setMemberBanner] = useState(null);

  const lastInitModeRef = useRef('');

  const pushToast = useCallback((type, title, detail = '') => {
    const id = `${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
    setToasts((prev) => [{ id, type, title, detail }, ...prev].slice(0, 4));
    setTimeout(() => {
      setToasts((prev) => prev.filter((t) => t.id !== id));
    }, 4200);
  }, []);

  const dismissToast = useCallback((id) => {
    setToasts((prev) => prev.filter((t) => t.id !== id));
  }, []);

  const recordMetric = useCallback((res) => {
    const entry = {
      id: `${Date.now()}-${Math.random().toString(36).slice(2, 6)}`,
      endpoint: res.endpoint,
      dbMode: res.dbMode,
      httpStatus: res.httpStatus,
      success: res.success,
      executionTimeMs: res.executionTimeMs,
      databaseName:
        res.data?.databaseName ||
        (res.dbMode === 'old' ? 'FitLifeHub_BCNF_Old' : 'FitLifeHub_Physical_New'),
      timestamp: new Date().toLocaleTimeString('vi-VN', { hour12: false }),
    };
    if (entry.executionTimeMs > 0 || entry.httpStatus !== 403) {
      setLastMetric(entry);
    }
    setMetricHistory((prev) => [entry, ...prev].slice(0, 10));
  }, []);

  const apiRequest = useCallback(
    async (path, options = {}) => {
      const effectiveMode = options.dbMode || dbMode;
      const effectiveRole = options.roleKey || roleKey;
      const res = await fetchFitLifeApi(path, {
        ...options,
        dbMode: effectiveMode,
        roleKey: effectiveRole,
      });
      if (!options.silentTelemetry) {
        recordMetric(res);
      }
      return res;
    },
    [dbMode, roleKey, recordMetric]
  );

  const checkHealth = useCallback(
    async (overrideMode) => {
      const targetMode = overrideMode || dbMode;
      setHealthState((prev) => ({ ...prev, loading: true }));
      const res = await fetchFitLifeApi('/health', { dbMode: targetMode, roleKey });
      recordMetric(res);

      if (res.success && res.data) {
        setHealthState({
          loading: false,
          online: true,
          databaseName: res.data.databaseName,
          userTableCount: res.data.userTableCount,
          storedProcCount: res.data.storedProcCount,
          nonClusteredIndexCount: res.data.nonClusteredIndexCount,
          executionTimeMs: res.executionTimeMs,
        });
      } else {
        setHealthState((prev) => ({
          ...prev,
          loading: false,
          online: false,
          databaseName: targetMode === 'old' ? 'FitLifeHub_BCNF_Old' : 'FitLifeHub_Physical_New',
          executionTimeMs: res.executionTimeMs,
        }));
      }
      return res;
    },
    [dbMode, roleKey, recordMetric]
  );

  // Tự nạp health & danh sách chi nhánh khi đổi dbMode
  useEffect(() => {
    if (lastInitModeRef.current === dbMode) return;
    lastInitModeRef.current = dbMode;
    checkHealth(dbMode);
    fetchFitLifeApi('/meta/branches', { dbMode, roleKey: 'Role_GiamDoc' }).then((res) => {
      if (res.success && Array.isArray(res.data) && res.data.length > 0) {
        setBranches(res.data);
      }
    });
  }, [dbMode]); // eslint-disable-line react-hooks/exhaustive-deps

  const setDbMode = useCallback((nextMode) => {
    setDbModeState(nextMode === 'old' ? 'old' : 'new');
  }, []);

  const setRoleKey = useCallback((nextRoleKey) => {
    if (ROLE_PROFILES[nextRoleKey]) {
      setRoleKeyState(nextRoleKey);
    }
  }, []);

  const currentRole = ROLE_PROFILES[roleKey] || ROLE_PROFILES.Role_GiamDoc;
  const activeBranch = useMemo(
    () => branches.find((b) => b.MaCN === activeBranchId) || branches[0],
    [branches, activeBranchId]
  );

  const value = useMemo(
    () => ({
      dbMode,
      setDbMode,
      roleKey,
      setRoleKey,
      currentRole,
      activeBranchId,
      setActiveBranchId,
      activeBranch,
      branches,
      healthState,
      checkHealth,
      lastMetric,
      metricHistory,
      apiRequest,
      toasts,
      pushToast,
      dismissToast,
      memberBanner,
      setMemberBanner,
    }),
    [
      dbMode,
      setDbMode,
      roleKey,
      setRoleKey,
      currentRole,
      activeBranchId,
      activeBranch,
      branches,
      healthState,
      checkHealth,
      lastMetric,
      metricHistory,
      apiRequest,
      toasts,
      pushToast,
      dismissToast,
      memberBanner,
    ]
  );

  return <DemoControlContext.Provider value={value}>{children}</DemoControlContext.Provider>;
}

export function useDemoControl() {
  const ctx = useContext(DemoControlContext);
  if (!ctx) {
    throw new Error('useDemoControl phải được gọi bên trong <DemoControlProvider>');
  }
  return ctx;
}
