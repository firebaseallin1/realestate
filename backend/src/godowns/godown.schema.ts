import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { SchemaTypes, Types } from 'mongoose';
import type { HydratedDocument } from 'mongoose';
import { PAYMENT_METHODS } from '../bookings/booking.schema.js';
import { MaterialReceipt, MaterialReceiptSchema } from '../projects/project.schema.js';

/**
 * A site's godown: material bought in bulk (cement, sand, steel) and issued
 * to the houses on that site's plots. One per site, made on first use.
 */
@Schema({ timestamps: true, collection: 'godowns' })
export class Godown {
  @Prop({ type: SchemaTypes.ObjectId, required: true, unique: true })
  siteId: Types.ObjectId;

  /** Changed by every purchase, issue and payment, so changes at the same moment take turns. */
  @Prop({ type: Number, default: 0 })
  revision: number;
}
export type GodownDocument = HydratedDocument<Godown>;
export const GodownSchema = SchemaFactory.createForClass(Godown);

const childOfSite = { type: SchemaTypes.ObjectId, required: true, index: true };

/** One material held in a godown, e.g. Cement (OPC 53) in bags. */
@Schema({ timestamps: true, collection: 'godownItems' })
export class GodownItem {
  @Prop(childOfSite)
  siteId: Types.ObjectId;

  @Prop({ type: String, required: true })
  name: string;

  @Prop({ type: String, required: true })
  unit: string;

  /** Everything bought in; the stock is this less [issued]. */
  @Prop({ type: Number, default: 0 })
  purchased: number;

  @Prop({ type: Number, default: 0 })
  issued: number;

  /** The latest purchase's rate: what an issue to a house is charged at. */
  @Prop({ type: Number, required: true })
  ratePaise: number;

  /** What every purchase cost together: what the suppliers are owed. */
  @Prop({ type: Number, default: 0 })
  purchasedPaise: number;

  /** The latest purchase's day and supplier. */
  @Prop({ type: String, required: true })
  date: string;

  @Prop({ type: String, default: '' })
  supplier: string;

  /** Every purchase, oldest first. */
  @Prop({ type: [MaterialReceiptSchema], default: [] })
  history: Types.DocumentArray<MaterialReceipt & { _id: Types.ObjectId }>;
}
export type GodownItemDocument = HydratedDocument<GodownItem>;
export const GodownItemSchema = SchemaFactory.createForClass(GodownItem);

/** A supplier's bill for material bought into a godown. */
@Schema({ timestamps: true, collection: 'godownBills' })
export class GodownBill {
  @Prop(childOfSite)
  siteId: Types.ObjectId;

  @Prop({ type: SchemaTypes.ObjectId, required: true })
  fileId: Types.ObjectId;

  @Prop({ type: String, default: '' })
  supplier: string;

  @Prop({ type: String, default: '' })
  billNumber: string;

  @Prop({ type: String, required: true })
  date: string;

  /** The file's SHA-256, to spot the same bill scanned again. */
  @Prop({ type: String, default: '' })
  fileSha256: string;
}
export type GodownBillDocument = HydratedDocument<GodownBill>;
export const GodownBillSchema = SchemaFactory.createForClass(GodownBill);

/** Money paid to a supplier for a godown item. */
@Schema({ timestamps: true, collection: 'godownPayments' })
export class GodownPayment {
  @Prop(childOfSite)
  siteId: Types.ObjectId;

  @Prop({ type: SchemaTypes.ObjectId, required: true })
  itemId: Types.ObjectId;

  @Prop({ type: Number, required: true })
  amountPaise: number;

  @Prop({ type: String, required: true })
  date: string;

  @Prop({ type: String, required: true, enum: PAYMENT_METHODS })
  method: string;

  @Prop({ type: String, default: '' })
  reference: string;

  @Prop({ type: SchemaTypes.ObjectId, required: true })
  createdBy: Types.ObjectId;

  /** Set when paid from Payments: the supplier it was paid to, and that payment. */
  @Prop({ type: SchemaTypes.ObjectId, default: null })
  supplierId: Types.ObjectId | null;

  @Prop({ type: SchemaTypes.ObjectId, default: null, index: true })
  supplierPaymentId: Types.ObjectId | null;
}
export type GodownPaymentDocument = HydratedDocument<GodownPayment>;
export const GodownPaymentSchema = SchemaFactory.createForClass(GodownPayment);

/**
 * Stock sent from a godown to one house. The house carries its cost; the
 * supplier is paid from the godown, so nothing is due on the house.
 */
@Schema({ timestamps: true, collection: 'stockIssues' })
export class StockIssue {
  @Prop(childOfSite)
  siteId: Types.ObjectId;

  @Prop({ type: SchemaTypes.ObjectId, required: true, index: true })
  itemId: Types.ObjectId;

  /** The house's project. */
  @Prop({ type: SchemaTypes.ObjectId, required: true, index: true })
  projectId: Types.ObjectId;

  @Prop({ type: SchemaTypes.ObjectId, required: true })
  bookingId: Types.ObjectId;

  /** The item's name and unit when issued. */
  @Prop({ type: String, required: true })
  name: string;

  @Prop({ type: String, required: true })
  unit: string;

  @Prop({ type: Number, required: true })
  quantity: number;

  /** The godown's latest purchase rate when issued. */
  @Prop({ type: Number, required: true })
  ratePaise: number;

  @Prop({ type: Number, required: true })
  amountPaise: number;

  @Prop({ type: String, required: true })
  date: string;

  @Prop({ type: String, default: '' })
  note: string;

  @Prop({ type: SchemaTypes.ObjectId, required: true })
  issuedById: Types.ObjectId;

  @Prop({ type: String, required: true })
  issuedByName: string;
}
export type StockIssueDocument = HydratedDocument<StockIssue>;
export const StockIssueSchema = SchemaFactory.createForClass(StockIssue);
