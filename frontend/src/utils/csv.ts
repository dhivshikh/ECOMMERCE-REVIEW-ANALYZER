export function downloadCsv<T extends object>(filename: string, rows: T[]) {
  if (rows.length === 0) {
    return;
  }

  const keys = Object.keys(rows[0]);
  const csvRows = [keys.join(',')];

  rows.forEach((row) => {
    const values = keys.map((key) => {
      const value = String((row as Record<string, unknown>)[key] ?? '');
      const escaped = value.replace(/"/g, '""');
      return `"${escaped}"`;
    });
    csvRows.push(values.join(','));
  });

  const blob = new Blob([csvRows.join('\n')], { type: 'text/csv;charset=utf-8;' });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  document.body.removeChild(link);
  URL.revokeObjectURL(url);
}
