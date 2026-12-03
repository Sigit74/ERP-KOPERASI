import { lazy, type ComponentType } from 'react';

/** Lazy-load named export halaman tanpa mengubah struktur route. */
export const lazyPage = (
    loader: () => Promise<Record<string, unknown>>,
    exportName: string
) => lazy(async () => {
    const module = await loader();
    const component = module[exportName];
    if (!component) throw new Error(`Export halaman "${exportName}" tidak ditemukan.`);
    return { default: component as ComponentType };
});