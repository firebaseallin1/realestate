import { Prop, Schema, SchemaFactory } from '@nestjs/mongoose';
import { SchemaTypes, Types } from 'mongoose';
import type { HydratedDocument } from 'mongoose';

/** How long a QR code's link works. */
export const ENQUIRY_LINK_DAYS = 7;

/**
 * An EnquiryLink is the address behind a Sales Executive's QR code. Anyone
 * who scans it can send their details, which arrive as a new lead looked
 * after by the person who made the code. Making a new code stops the old.
 */
@Schema({ timestamps: true, collection: 'enquiryLinks' })
export class EnquiryLink {
  /** The random part of the address; whoever has it can send enquiries. */
  @Prop({ type: String, required: true, unique: true })
  token: string;

  @Prop({ type: SchemaTypes.ObjectId, required: true, index: true })
  ownerId: Types.ObjectId;

  @Prop({ type: String, required: true })
  ownerName: string;

  /** A code made for one site's board; null lets the visitor choose. */
  @Prop({ type: SchemaTypes.ObjectId, default: null })
  siteId: Types.ObjectId | null;

  @Prop({ type: String, default: '' })
  siteName: string;

  @Prop({ type: Date, required: true })
  expiresAt: Date;

  @Prop({ type: Date, default: null })
  stoppedAt: Date | null;

  /** Enquiries received through it. */
  @Prop({ type: Number, default: 0 })
  received: number;
}
export type EnquiryLinkDocument = HydratedDocument<EnquiryLink>;
export const EnquiryLinkSchema = SchemaFactory.createForClass(EnquiryLink);
