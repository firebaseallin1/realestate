import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { SchemaTypes, Types } from 'mongoose';
import type { HydratedDocument } from 'mongoose';
import { PAYMENT_METHODS } from '../bookings/booking.schema.js';
import { WORKER_TRADES } from '../projects/project.schema.js';

export const LABOUR_KINDS = ['worker', 'contractor'];

/** An in-house worker, on the company's books at a day amount. */
@Schema({ timestamps: true, collection: 'labourWorkers' })
export class LabourWorker {
  @Prop({ type: String, required: true })
  name: string;

  @Prop({ type: String, required: true, enum: WORKER_TRADES })
  trade: string;

  @Prop({ type: Number, required: true })
  dailyWagePaise: number;

  @Prop({ type: String, default: '' })
  phone: string;

  /** Inactive workers stay on the books but cannot be marked present. */
  @Prop({ type: Boolean, default: true })
  active: boolean;
}
export type LabourWorkerDocument = HydratedDocument<LabourWorker>;
export const LabourWorkerSchema = SchemaFactory.createForClass(LabourWorker);

/** A labour contractor, who brings a crew and is paid by the day. */
@Schema({ timestamps: true, collection: 'contractors' })
export class Contractor {
  @Prop({ type: String, required: true })
  name: string;

  @Prop({ type: String, default: '' })
  phone: string;

  /** What the crew does, e.g. "Centering" or "Masonry". */
  @Prop({ type: String, default: '' })
  work: string;

  @Prop({ type: Boolean, default: true })
  active: boolean;
}
export type ContractorDocument = HydratedDocument<Contractor>;
export const ContractorSchema = SchemaFactory.createForClass(Contractor);

/** A worker present, at the day amount they had that day. */
@Schema({ _id: false })
export class PresentWorker {
  @Prop({ type: SchemaTypes.ObjectId, required: true })
  workerId: Types.ObjectId;

  @Prop({ type: String, required: true })
  name: string;

  @Prop({ type: String, required: true })
  trade: string;

  @Prop({ type: Number, required: true })
  wagePaise: number;
}
export const PresentWorkerSchema = SchemaFactory.createForClass(PresentWorker);

/** A contractor's crew for the day: how many came and what the day costs. */
@Schema({ _id: false })
export class Crew {
  @Prop({ type: SchemaTypes.ObjectId, required: true })
  contractorId: Types.ObjectId;

  @Prop({ type: String, required: true })
  name: string;

  @Prop({ type: Number, required: true })
  members: number;

  @Prop({ type: Number, required: true })
  amountPaise: number;
}
export const CrewSchema = SchemaFactory.createForClass(Crew);

/**
 * One attendance sheet: who worked on a site on a day, and the houses they
 * worked on, which share its cost equally. A site can have several sheets a
 * day (crews on different houses), but a worker is on only one a day.
 */
@Schema({ timestamps: true, collection: 'attendance' })
export class Attendance {
  @Prop({ type: SchemaTypes.ObjectId, required: true, index: true })
  siteId: Types.ObjectId;

  @Prop({ type: String, required: true })
  siteName: string;

  @Prop({ type: String, required: true, index: true })
  date: string;

  /** The houses worked on, by booking, as the app addresses a project. */
  @Prop({ type: [SchemaTypes.ObjectId], required: true, index: true })
  bookingIds: Types.ObjectId[];

  @Prop({ type: [PresentWorkerSchema], default: [] })
  workers: PresentWorker[];

  @Prop({ type: [CrewSchema], default: [] })
  crews: Crew[];

  @Prop({ type: String, default: '' })
  note: string;

  @Prop({ type: SchemaTypes.ObjectId, required: true })
  markedById: Types.ObjectId;

  @Prop({ type: String, required: true })
  markedByName: string;
}
export type AttendanceDocument = HydratedDocument<Attendance>;
export const AttendanceSchema = SchemaFactory.createForClass(Attendance);

/** Wages paid to a worker, or a contractor paid for their crews. */
@Schema({ timestamps: true, collection: 'labourPayments' })
export class LabourPayment {
  @Prop({ type: String, required: true, enum: LABOUR_KINDS })
  kind: string;

  /** The worker's or the contractor's ID. */
  @Prop({ type: SchemaTypes.ObjectId, required: true, index: true })
  targetId: Types.ObjectId;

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
}
export type LabourPaymentDocument = HydratedDocument<LabourPayment>;
export const LabourPaymentSchema = SchemaFactory.createForClass(LabourPayment);

/** One document whose revision makes attendance and payments take turns. */
@Schema({ collection: 'labourLock' })
export class LabourLock {
  @Prop({ type: String, required: true, unique: true })
  key: string;

  @Prop({ type: Number, default: 0 })
  revision: number;
}
export const LabourLockSchema = SchemaFactory.createForClass(LabourLock);

/**
 * Each house's share of a sheet: the cost split equally across its houses,
 * the odd paise going to the first. [bookingIds] order decides who gets them.
 */
export function shareOf(sheet: { bookingIds: Types.ObjectId[]; workers: PresentWorker[]; crews: Crew[] }, bookingId: Types.ObjectId) {
  const total = sheetTotal(sheet);
  const count = sheet.bookingIds.length;
  const index = sheet.bookingIds.findIndex((id) => id.equals(bookingId));
  if (index === -1 || count === 0) return 0;
  const base = Math.floor(total / count);
  return base + (index < total - base * count ? 1 : 0);
}

export function sheetTotal(sheet: { workers: PresentWorker[]; crews: Crew[] }) {
  return sheet.workers.reduce((sum, w) => sum + w.wagePaise, 0) + sheet.crews.reduce((sum, c) => sum + c.amountPaise, 0);
}
