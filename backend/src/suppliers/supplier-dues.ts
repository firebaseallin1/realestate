/**
 * Works out what each supplier is owed. Every godown item and house
 * material is a payable: a total split into lines, one per delivery, each
 * from the supplier typed on it. Payments are made on the payable; one made
 * from Payments names a supplier and is applied to that supplier's lines
 * first. The rest (paid on the item itself) is applied oldest line first.
 */

/** The same supplier, however it was typed: "Sri Sai  Traders" and "sri sai traders". */
export const supplierKey = (name: string) => name.trim().replace(/\s+/g, ' ').toLowerCase();

export type Line = { key: string; amountPaise: number; date: string };
export type PaidLine = { amountPaise: number; supplierId: string | null };

/**
 * Lines that add up to [totalPaise]. A house material's total is its
 * quantity at the latest rate, so the deliveries may not add up to it: the
 * difference goes to the latest delivery, and lines past the total get nothing.
 */
export function fitLines(lines: Line[], totalPaise: number): Line[] {
  let left = totalPaise;
  const fitted = lines.map((line) => {
    const amountPaise = Math.max(0, Math.min(line.amountPaise, left));
    left -= amountPaise;
    return { ...line, amountPaise };
  });
  if (left > 0 && fitted.length > 0) fitted[fitted.length - 1].amountPaise += left;
  return fitted;
}

/** What is still unpaid on each line, in the same order. */
export function unpaidLines(lines: Line[], payments: PaidLine[], keysOf: (supplierId: string) => Set<string>): number[] {
  const unpaid = lines.map((line) => line.amountPaise);
  let pool = 0;
  const bySupplier = new Map<string, number>();
  for (const payment of payments) {
    if (payment.supplierId) {
      bySupplier.set(payment.supplierId, (bySupplier.get(payment.supplierId) ?? 0) + payment.amountPaise);
    } else {
      pool += payment.amountPaise;
    }
  }
  for (const [supplierId, amount] of bySupplier) {
    const keys = keysOf(supplierId);
    let left = amount;
    lines.forEach((line, i) => {
      if (left > 0 && keys.has(line.key)) {
        const take = Math.min(left, unpaid[i]);
        unpaid[i] -= take;
        left -= take;
      }
    });
    // A supplier's lines that have since changed: the rest pays the oldest lines.
    pool += left;
  }
  for (let i = 0; i < unpaid.length && pool > 0; i++) {
    const take = Math.min(pool, unpaid[i]);
    unpaid[i] -= take;
    pool -= take;
  }
  return unpaid;
}
