/** Shared by a house's materials and a site's godown stock. */

/** Rounded to the paisa, like a bill. */
export const amountOf = (quantity: number, ratePaise: number) => Math.round(quantity * ratePaise);

/** Quantities keep three decimals, so 0.1 + 0.2 stays 0.3. */
export const roundQuantity = (quantity: number) => Math.round(quantity * 1000) / 1000;

/** The same material, however it was typed: "Cement  OPC" and "cement opc". */
export const materialKey = (name: string, unit: string) =>
  `${name.trim().replace(/\s+/g, ' ').toLowerCase()}|${unit.trim().toLowerCase()}`;

/** A day such as "12 Nov 2026". */
export const dayLabel = (date: Date) =>
  date.toLocaleDateString('en-IN', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Kolkata' });

export const rupees = (paise: number) => `₹${(paise / 100).toLocaleString('en-IN')}`;
