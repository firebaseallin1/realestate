import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { SchemaTypes, Types } from 'mongoose';
import type { HydratedDocument } from 'mongoose';
import { PAYMENT_METHODS } from '../bookings/booking.schema.js';

/**
 * A material supplier. Purchases name a supplier as typed; those whose name
 * (or one of [aliases]) matches, ignoring case and spaces, are theirs.
 */
@Schema({ timestamps: true, collection: 'suppliers' })
export class Supplier {
  @Prop({ type: String, required: true })
  name: string;

  @Prop({ type: String, default: '' })
  phone: string;

  @Prop({ type: String, default: '' })
  gstin: string;

  /** What they supply, e.g. "Cement, steel". */
  @Prop({ type: String, default: '' })
  supplies: string;

  /** Owed to them from before purchases were kept here. */
  @Prop({ type: Number, default: 0 })
  openingBalancePaise: number;

  /** Other names their purchases were typed with, as keys. */
  @Prop({ type: [String], default: [] })
  aliases: string[];

  @Prop({ type: Boolean, default: true })
  active: boolean;

  /** Changed by every payment, so payments at the same moment take turns. */
  @Prop({ type: Number, default: 0 })
  revision: number;
}
export type SupplierDocument = HydratedDocument<Supplier>;
export const SupplierSchema = SchemaFactory.createForClass(Supplier);

/**
 * Money paid to a supplier from Payments. [openingPaise] went to their
 * opening balance; the rest was recorded on their unpaid godown items and
 * house materials, oldest first, as payments naming this one.
 */
@Schema({ timestamps: true, collection: 'supplierPayments' })
export class SupplierPayment {
  @Prop({ type: SchemaTypes.ObjectId, required: true, index: true })
  supplierId: Types.ObjectId;

  @Prop({ type: Number, required: true })
  amountPaise: number;

  @Prop({ type: Number, default: 0 })
  openingPaise: number;

  @Prop({ type: String, required: true })
  date: string;

  @Prop({ type: String, required: true, enum: PAYMENT_METHODS })
  method: string;

  @Prop({ type: String, default: '' })
  reference: string;

  @Prop({ type: SchemaTypes.ObjectId, required: true })
  createdBy: Types.ObjectId;

  @Prop({ type: String, default: '' })
  createdByName: string;
}
export type SupplierPaymentDocument = HydratedDocument<SupplierPayment>;
export const SupplierPaymentSchema = SchemaFactory.createForClass(SupplierPayment);
