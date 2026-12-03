const EXCEL_MIME_TYPE = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

const normalizeCellValue = (value: any): any => {
    if (value === null || value === undefined) return '';
    if (value instanceof Date) return value.toISOString();
    if (typeof value === 'object') {
        // ExcelJS memakai objek khusus untuk formula, hyperlink, dan rich text.
        if ('result' in value) return value.result ?? '';
        if ('text' in value) return value.text ?? '';
        if ('richText' in value && Array.isArray(value.richText)) {
            return value.richText.map((part: any) => part.text).join('');
        }
    }
    return value;
};

const downloadBuffer = (buffer: ArrayBuffer, fileName: string) => {
    const blob = new Blob([buffer], { type: EXCEL_MIME_TYPE });
    const url = URL.createObjectURL(blob);
    const anchor = document.createElement('a');
    anchor.href = url;
    anchor.download = fileName;
    document.body.appendChild(anchor);
    anchor.click();
    anchor.remove();
    window.setTimeout(() => URL.revokeObjectURL(url), 1000);
};

/**
 * Mengekspor array objek ke file Excel.
 * Library dimuat secara dinamis agar tidak membebani bundle awal aplikasi.
 */
export const exportToExcel = async (
    data: any[],
    fileName: string,
    sheetName: string = 'Sheet1'
): Promise<void> => {
    try {
        if (!data.length) {
            alert('Tidak ada data untuk diekspor.');
            return;
        }

        const { Workbook } = await import('exceljs');
        const workbook = new Workbook();
        const safeSheetName = sheetName.replace(/[[\]*?:/\\]/g, '-').slice(0, 31) || 'Sheet1';
        const worksheet = workbook.addWorksheet(safeSheetName);
        const headers = Object.keys(data[0]);

        worksheet.columns = headers.map((header) => ({
            header,
            key: header,
            width: Math.min(Math.max(header.length + 4, 14), 40),
        }));
        worksheet.addRows(data);
        worksheet.getRow(1).font = { bold: true };
        worksheet.views = [{ state: 'frozen', ySplit: 1 }];

        const buffer = await workbook.xlsx.writeBuffer();
        downloadBuffer(buffer as ArrayBuffer, `${fileName}.xlsx`);
    } catch (error: any) {
        console.error('Excel export error:', error);
        alert(`Gagal mengekspor Excel: ${error?.message || 'Kesalahan tidak diketahui'}`);
    }
};

/**
 * Membaca worksheet pertama dan mengubahnya menjadi array objek.
 * Baris pertama dianggap sebagai header.
 */
export const importFromExcel = async (file: File): Promise<any[]> => {
    const { Workbook } = await import('exceljs');
    const workbook = new Workbook();
    await workbook.xlsx.load(await file.arrayBuffer());

    const worksheet = workbook.worksheets[0];
    if (!worksheet) return [];

    const headers: string[] = [];
    const result: any[] = [];

    worksheet.eachRow((row, rowNumber) => {
        if (rowNumber === 1) {
            row.eachCell({ includeEmpty: true }, (cell, columnNumber) => {
                headers[columnNumber] = String(cell.text || '').trim();
            });
            return;
        }

        const item: Record<string, any> = {};
        let hasValue = false;

        headers.forEach((header, columnNumber) => {
            if (!header) return;
            const value = normalizeCellValue(row.getCell(columnNumber).value);
            if (value !== '') hasValue = true;
            item[header] = value;
        });

        if (hasValue) result.push(item);
    });

    return result;
};

/** Membuka dialog print browser dengan judul dokumen sementara. */
export const printReport = (title: string) => {
    const originalTitle = document.title;
    document.title = title;
    window.print();
    document.title = originalTitle;
};