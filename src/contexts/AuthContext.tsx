import React, { createContext, PropsWithChildren, useContext, useEffect, useMemo, useState } from 'react';
import type { Session, User } from '@supabase/supabase-js';
import { hasBackendConfig, supabase } from '../lib/supabase';

interface AuthContextValue {
    session: Session | null;
    user: User | null;
    roles: string[];
    loading: boolean;
    hasRole: (...roles: string[]) => boolean;
}

const AuthContext = createContext<AuthContextValue | undefined>(undefined);

export const AuthProvider = ({ children }: PropsWithChildren) => {
    const [session, setSession] = useState<Session | null>(null);
    const [roles, setRoles] = useState<string[]>([]);
    const [loading, setLoading] = useState(true);

    useEffect(() => {
        if (!hasBackendConfig()) {
            setLoading(false);
            return;
        }

        let mounted = true;

        supabase.auth.getSession()
            .then(({ data }) => {
                if (mounted) setSession(data.session);
            })
            .catch((error) => console.error('Gagal membaca sesi:', error))
            .finally(() => {
                if (mounted) setLoading(false);
            });

        const { data: { subscription } } = supabase.auth.onAuthStateChange((_event, nextSession) => {
            if (mounted) setSession(nextSession);
        });

        return () => {
            mounted = false;
            subscription.unsubscribe();
        };
    }, []);

    useEffect(() => {
        const userId = session?.user?.id;
        if (!userId || !hasBackendConfig()) {
            setRoles([]);
            return;
        }

        let active = true;
        supabase
            .from('user_roles')
            .select('roles(name)')
            .eq('user_id', userId)
            .then(({ data, error }) => {
                if (!active) return;
                if (error) {
                    console.warn('Role pengguna tidak dapat dimuat:', error.message);
                    setRoles([]);
                    return;
                }
                const names = (data || [])
                    .map((row: any) => row.roles?.name)
                    .filter(Boolean);
                setRoles(names);
            });

        return () => {
            active = false;
        };
    }, [session?.user?.id]);

    const value = useMemo<AuthContextValue>(() => ({
        session,
        user: session?.user ?? null,
        roles,
        loading,
        hasRole: (...allowedRoles: string[]) => allowedRoles.some((role) => roles.includes(role)),
    }), [session, roles, loading]);

    return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
};

export const useAuth = (): AuthContextValue => {
    const context = useContext(AuthContext);
    if (!context) throw new Error('useAuth harus digunakan di dalam AuthProvider.');
    return context;
};