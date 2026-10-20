import React, { createContext, useContext, useState, useEffect } from 'react';
import { getDesktopHost, trackHostState } from '../companion/desktop-host';
import { toaster } from '../components/ui/toaster';

export type ModeType = 'window' | 'pet';

interface ModeContextType {
  mode: ModeType;
  setMode: (mode: ModeType) => void;
  isElectron: boolean;
  isDesktop: boolean;
}

const ModeContext = createContext<ModeContextType | undefined>(undefined);

export const ModeProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [mode, setModeState] = useState<ModeType>('window');
  const isElectron = window.api !== undefined;
  const host = getDesktopHost(window);
  const isDesktop = isElectron || !!host;

  const setMode = (newMode: ModeType) => {
    if (newMode === 'pet' && !isDesktop) {
      toaster.create({
        title: "Pet mode unavailable",
        description: "Pet mode is only available in the desktop application",
        type: "info",
        duration: 2000,
      });
      return;
    }

    if (host) {
      void host.setMode(newMode).catch(() => {
        toaster.create({ title: '窗口切换失败，请重试', type: 'error' });
        void host.ready();
      });
      return;
    }

    // Electron-specific mode change
    if (isElectron && window.api) {
      (window.api as any).setMode(newMode);
    } else {
      setModeState(newMode);
    }
  };

  useEffect(() => {
    if (!host) return undefined;
    let disposed = false;
    const accept = trackHostState(state => { if (!disposed) setModeState(state.mode); });
    const unsubscribe = host.subscribe(accept);
    void host.ready().then(accept).catch(() => {
      if (!disposed) toaster.create({ title: '原生窗口连接失败，请重新打开', type: 'error' });
    });
    return () => { disposed = true; unsubscribe(); };
  }, [host]);

  // Listen for mode changes from main process
  useEffect(() => {
    if (isElectron && window.electron) {
      const handlePreModeChange = (_event: any, newMode: ModeType) => {
        // Use double requestAnimationFrame to ensure UI is ready
        requestAnimationFrame(() => {
          requestAnimationFrame(() => {
            // Tell main process we're ready for the actual mode change
            window.electron?.ipcRenderer.send('renderer-ready-for-mode-change', newMode);
          });
        });
      };

      const handleModeChanged = (_event: any, newMode: ModeType) => {
        setModeState(newMode);
        // After mode is set, tell main process the UI has been updated
        requestAnimationFrame(() => {
          requestAnimationFrame(() => {
            window.electron?.ipcRenderer.send('mode-change-rendered');
          });
        });
      };

      // Listen for pre-mode-changed and mode-changed events
      window.electron.ipcRenderer.on('pre-mode-changed', handlePreModeChange);
      window.electron.ipcRenderer.on('mode-changed', handleModeChanged);

      return () => {
        if (window.electron) {
          window.electron.ipcRenderer.removeListener('pre-mode-changed', handlePreModeChange);
          window.electron.ipcRenderer.removeListener('mode-changed', handleModeChanged);
        }
      };
    }
    return undefined;
  }, [isElectron]);

  return (
    <ModeContext.Provider value={{ mode, setMode, isElectron, isDesktop }}>
      {children}
    </ModeContext.Provider>
  );
};

export const useMode = (): ModeContextType => {
  const context = useContext(ModeContext);
  if (context === undefined) {
    throw new Error('useMode must be used within a ModeProvider');
  }
  return context;
}; 