import React from 'react';
import { Navigate, Outlet, useLocation } from 'react-router-dom';
import { Loader2 } from 'lucide-react';
import { useAuth } from '../../contexts/AuthContext';
import { isDemoMode } from '../../lib/supabase';

interface ProtectedRouteProps {
    allowedRoles?: string[];
}

export const ProtectedRoute = ({ allowedRoles }: ProtectedRouteProps) => {
    const { session, roles, loading } = useAuth();
    const location = useLocation();

    if (loading) {
        return (
            <div className="min-h-screen flex items-center justify-center bg-slate-950 text-white">
                <div className="flex items-center gap-3 text-sm font-bold">
                    <Loader2 className="animate-spin" size={22} />
                    Memeriksa sesi...
                </div>
            </div>
        );
    }

    if (!session && !isDemoMode()) {
        return <Navigate to="/" replace state={{ from: location.pathname }} />;
    }

    if (allowedRoles?.length && !isDemoMode()) {
        const allowed = allowedRoles.some((role) => roles.includes(role));
        if (!allowed) return <Navigate to="/dashboard" replace />;
    }

    return <Outlet />;
};