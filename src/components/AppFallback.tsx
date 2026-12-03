import React from 'react';

export const RouteLoader = () => (
    <div className="min-h-screen flex items-center justify-center bg-slate-950 text-white">
        <div className="flex flex-col items-center gap-4">
            <div className="w-10 h-10 border-4 border-blue-500 border-t-transparent rounded-full animate-spin" />
            <p className="text-xs font-bold uppercase tracking-widest text-slate-400">Memuat modul...</p>
        </div>
    </div>
);

interface ErrorBoundaryState {
    error: Error | null;
}

export class ErrorBoundary extends React.Component<React.PropsWithChildren, ErrorBoundaryState> {
    state: ErrorBoundaryState = { error: null };

    static getDerivedStateFromError(error: Error): ErrorBoundaryState {
        return { error };
    }

    componentDidCatch(error: Error, info: React.ErrorInfo) {
        console.error('Application error:', error, info);
    }

    render() {
        if (!this.state.error) return this.props.children;

        return (
            <div className="min-h-screen bg-slate-950 text-white flex items-center justify-center p-6">
                <div className="max-w-lg w-full bg-white text-slate-900 rounded-3xl p-8 shadow-2xl">
                    <p className="text-xs font-black uppercase tracking-widest text-red-600 mb-3">Terjadi kesalahan</p>
                    <h1 className="text-2xl font-black mb-3">Modul tidak dapat ditampilkan</h1>
                    <p className="text-sm text-slate-500 mb-6">
                        Muat ulang aplikasi. Jika masalah berulang, periksa koneksi Supabase dan konfigurasi deployment.
                    </p>
                    {import.meta.env.DEV && (
                        <pre className="text-xs bg-slate-100 rounded-xl p-4 overflow-auto mb-6 whitespace-pre-wrap">
                            {this.state.error.message}
                        </pre>
                    )}
                    <button
                        onClick={() => window.location.reload()}
                        className="w-full bg-blue-600 hover:bg-blue-700 text-white py-3 rounded-xl font-bold"
                    >
                        Muat Ulang Aplikasi
                    </button>
                </div>
            </div>
        );
    }
}