const trimTrailingSlash = (value: string) => value.replace(/\/+$/, '');

/** URL aplikasi tanpa hash, digunakan untuk redirect Auth dan tautan publik. */
export const getAppBaseUrl = (): string => {
    const configuredUrl = import.meta.env.VITE_PUBLIC_APP_URL?.trim();
    if (configuredUrl) return trimTrailingSlash(configuredUrl);

    const baseUrl = new URL(import.meta.env.BASE_URL || './', window.location.href);
    baseUrl.hash = '';
    baseUrl.search = '';
    return trimTrailingSlash(baseUrl.toString());
};

/** Membuat URL route HashRouter, misalnya https://erp.domain.id/#/reset-password. */
export const getHashRouteUrl = (route: string): string => {
    const normalizedRoute = route.startsWith('/') ? route : `/${route}`;
    return `${getAppBaseUrl()}/#${normalizedRoute}`;
};