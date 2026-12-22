import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectModel } from '@nestjs/mongoose';
import { randomBytes } from 'node:crypto';
import { Types } from 'mongoose';
import type { Model } from 'mongoose';
import { AppError } from '../common/app-error.js';
import { todayInIndia } from '../common/validators.js';
import { Site } from '../sites/site.schema.js';
import type { UserDocument } from '../users/user.schema.js';
import { NewEnquiryLinkDto, PublicEnquiryDto } from './dto/lead.dto.js';
import { ENQUIRY_LINK_DAYS, EnquiryLink } from './enquiry-link.schema.js';
import type { EnquiryLinkDocument } from './enquiry-link.schema.js';
import { Lead } from './lead.schema.js';
import { workOf } from './leads.service.js';

const DAY_MS = 24 * 60 * 60 * 1000;
const siteGone = () => new AppError('NOT_FOUND', 'This site no longer exists.', HttpStatus.NOT_FOUND);

/** The last 10 digits: "+91 98480-12345" and "9848012345" are the same person. */
const mobileKey = (mobile: string) => mobile.replace(/\D/g, '').slice(-10);

/**
 * EnquiryService runs the enquiry QR codes: a Sales Executive (or Admin)
 * makes one, and visitors who scan it fill in their details themselves,
 * which arrive as a new lead to follow up.
 */
@Injectable()
export class EnquiryService {
  constructor(
    @InjectModel(EnquiryLink.name) private readonly links: Model<EnquiryLink>,
    @InjectModel(Lead.name) private readonly leads: Model<Lead>,
    @InjectModel(Site.name) private readonly sites: Model<Site>,
  ) {}

  /** The user's code that still works, if any. */
  async current(me: UserDocument) {
    const link = await this.links
      .findOne({ ownerId: me._id, stoppedAt: null, expiresAt: { $gt: new Date() } })
      .sort({ createdAt: -1 });
    return { link: link ? this.toJson(link) : null };
  }

  /** A new code for the next 7 days; the user's earlier one stops. */
  async create(dto: NewEnquiryLinkDto, me: UserDocument) {
    let siteName = '';
    if (dto.siteId) {
      const site = await this.sites.findById(dto.siteId);
      if (!site) throw siteGone();
      siteName = site.name;
    }
    await this.stop(me);
    const link = await this.links.create({
      token: randomBytes(18).toString('base64url'),
      ownerId: me._id,
      ownerName: me.name,
      siteId: dto.siteId ? new Types.ObjectId(dto.siteId) : null,
      siteName,
      expiresAt: new Date(Date.now() + ENQUIRY_LINK_DAYS * DAY_MS),
    });
    return { link: this.toJson(link) };
  }

  /** Stops the user's code at once. */
  async stop(me: UserDocument) {
    await this.links.updateMany({ ownerId: me._id, stoppedAt: null }, { stoppedAt: new Date() });
    return { link: null };
  }

  /** What the form shows a visitor: who it goes to and the sites to pick. */
  async form(token: string) {
    const link = await this.working(token);
    const sites = link.siteId
      ? []
      : (await this.sites.find({}, { name: 1, location: 1 }).sort({ name: 1 })).map((site) => ({
          id: site.id as string,
          name: site.name,
          location: site.location,
        }));
    return {
      siteId: link.siteId?.toString() ?? null,
      siteName: link.siteName,
      contactName: link.ownerName,
      sites,
    };
  }

  /**
   * A visitor's details become a new lead for the code's owner, to call
   * today. Someone already enquiring is not added twice: their lead gets a
   * note instead, without telling the visitor whose lead it is.
   */
  async submit(token: string, dto: PublicEnquiryDto) {
    const link = await this.working(token);
    let siteId = link.siteId;
    let siteName = link.siteName;
    if (!siteId && dto.siteId) {
      const site = await this.sites.findById(dto.siteId);
      if (!site) throw siteGone();
      siteId = site._id;
      siteName = site.name;
    }

    const today = todayInIndia();
    const key = mobileKey(dto.mobile);
    const existing = await this.leads.findOne({ mobileKey: key });
    if (existing) {
      const said = [
        `Enquired again by QR code on ${today}`,
        siteName && `site: ${siteName}`,
        dto.notes && `"${dto.notes}"`,
      ].filter(Boolean);
      existing.notes = [existing.notes, said.join(' · ')].filter(Boolean).join('\n').slice(-1000);
      await existing.save();
    } else {
      await this.leads.create({
        name: dto.name,
        mobile: dto.mobile,
        mobileKey: key,
        email: dto.email ?? '',
        area: dto.area ?? '',
        source: 'qrCode',
        siteId,
        siteName,
        interest: dto.interest ?? null,
        budgetPaise: dto.budgetPaise ?? null,
        ...workOf(dto),
        notes: dto.notes ?? '',
        status: 'newLead',
        nextFollowUp: today,
        ownerId: link.ownerId,
        ownerName: link.ownerName,
      });
    }
    await this.links.updateOne({ _id: link._id }, { $inc: { received: 1 } });
    return { received: true, contactName: link.ownerName };
  }

  /** The code, if it has not expired or been replaced. */
  private async working(token: string): Promise<EnquiryLinkDocument> {
    const link = typeof token === 'string' && token.length <= 64 ? await this.links.findOne({ token }) : null;
    if (!link || link.stoppedAt || link.expiresAt <= new Date()) {
      throw new AppError(
        'LINK_EXPIRED',
        'This enquiry form has expired. Please ask our team for a new QR code.',
        HttpStatus.GONE,
      );
    }
    return link;
  }

  private toJson(link: EnquiryLinkDocument) {
    return {
      token: link.token,
      siteId: link.siteId?.toString() ?? null,
      siteName: link.siteName,
      expiresAt: link.expiresAt.toISOString(),
      received: link.received,
    };
  }
}
