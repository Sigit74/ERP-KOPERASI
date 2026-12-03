import { createClient } from '@supabase/supabase-js';

const URL_STORAGE_KEY = 'simultan_sb_url';
const KEY_STORAGE_KEY = 'simultan_sb_key';

const readStorage = (key: string): string => {
    try {
        return localStorage.getItem(key)?.trim() || '';
    } catch {
        return '';
    }
};

const normalizeSupabaseUrl = (value: string): string | null => {
    if (!value) return null;
    try {
        const url = new URL(value);
        const isLocalhost = ['localhost', '127.0.0.1'].includes(url.hostname);
        if (url.protocol !== 'https:' && !(isLocalhost && url.protocol === 'http:')) return null;
        return url.toString().replace(/\/+$/, '');
    } catch {
        return null;
    }
};

const runtimeSetting = import.meta.env.VITE_ALLOW_RUNTIME_SUPABASE_CONFIG;

/** Konfigurasi runtime hanya untuk development kecuali diaktifkan secara eksplisit. */
export const allowRuntimeSupabaseConfig =
    runtimeSetting !== undefined ? runtimeSetting === 'true' : import.meta.env.DEV;

const envUrl = normalizeSupabaseUrl(import.meta.env.VITE_SUPABASE_URL?.trim() || '');
const envKey = import.meta.env.VITE_SUPABASE_ANON_KEY?.trim() || '';
const storedUrl = allowRuntimeSupabaseConfig ? normalizeSupabaseUrl(readStorage(URL_STORAGE_KEY)) : null;
const storedKey = allowRuntimeSupabaseConfig ? readStorage(KEY_STORAGE_KEY) : '';

const envConfigured = Boolean(envUrl && envKey);
const localConfigured = Boolean(storedUrl && storedKey);

export const supabaseConnection = {
    url: envConfigured ? envUrl! : localConfigured ? storedUrl! : '',
    key: envConfigured ? envKey : localConfigured ? storedKey : '',
    source: envConfigured ? 'environment' as const : localConfigured ? 'local' as const : 'none' as const,
    configured: envConfigured || localConfigured,
};

// Client tetap dibuat agar modul tidak crash sebelum konfigurasi diisi.
// Query harus dicegah oleh pemanggil ketika isConfigured() bernilai false.
export const supabase = createClient(
    supabaseConnection.url || 'https://unconfigured.supabase.co',
    supabaseConnection.key || 'unconfigured',
    {
        auth: {
            persistSession: true,
            autoRefreshToken: true,
            detectSessionInUrl: true,
            storageKey: 'simultan-auth-token',
        },
    }
);

/** True jika backend tersedia dan aplikasi tidak sedang dalam mode demo. */
export const isConfigured = (): boolean => supabaseConnection.configured && !isDemoMode();

/** Status konfigurasi fisik backend, terlepas dari mode demo. */
export const hasBackendConfig = (): boolean => supabaseConnection.configured;

export const isDemoEnabled = (): boolean => import.meta.env.VITE_ENABLE_DEMO === 'true';

export const isDemoMode = (): boolean => {
    if (!isDemoEnabled()) return false;
    try {
        return localStorage.getItem('simultan_demo_mode') === 'true';
    } catch {
        return false;
    }
};

export const updateSupabaseConfig = (url: string, key: string) => {
    if (!allowRuntimeSupabaseConfig) {
        throw new Error('Konfigurasi runtime dinonaktifkan. Gunakan environment variable saat build/deployment.');
    }

    const normalizedUrl = normalizeSupabaseUrl(url.trim());
    const normalizedKey = key.trim();
    if (!normalizedUrl) throw new Error('URL Supabase tidak valid. Gunakan URL HTTPS yang benar.');
    if (normalizedKey.length < 20) throw new Error('Anon/publishable key Supabase tidak valid.');

    localStorage.setItem(URL_STORAGE_KEY, normalizedUrl);
    localStorage.setItem(KEY_STORAGE_KEY, normalizedKey);
};

export const clearSupabaseConfig = () => {
    localStorage.removeItem(URL_STORAGE_KEY);
    localStorage.removeItem(KEY_STORAGE_KEY);
};

/** Logout tanpa menghapus konfigurasi backend atau branding aplikasi. */
export const logout = async () => {
    try {
        if (isConfigured()) await supabase.auth.signOut();
    } catch (error) {
        console.error('Logout error:', error);
    } finally {
        localStorage.removeItem('simultan_demo_mode');
        localStorage.removeItem('simultan_member_session');
        window.location.hash = '/';
        window.location.reload();
    }
};