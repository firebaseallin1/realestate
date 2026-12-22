import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectConnection, InjectModel } from '@nestjs/mongoose';
import { isValidObjectId, Types } from 'mongoose';
import type { ClientSession, Connection, Model } from 'mongoose';
import { Booking } from '../bookings/booking.schema.js';
import { AppError } from '../common/app-error.js';
import { amountOf, dayLabel, materialKey, roundQuantity, rupees } from '../common/materials.js';
import { toFileJson } from '../files/file.schema.js';
import { FilesService } from '../files/files.service.js';
import { Project } from '../projects/project.schema.js';
import { ProjectsService } from '../projects/projects.service.js';
import { Site } from '../sites/site.schema.js';
import { UserRole } from '../users/user.schema.js';
import type { UserDocument } from '../users/user.schema.js';
import type { AddGodownPaymentDto, AddMaterialBillDto, IssueStockDto, SaveMaterialDto } from './dto/godown.dto.js';
import { Godown, GodownBill, GodownItem, GodownPayment, StockIssue } from './godown.schema.js';
import type { GodownItemDocument } from './godown.schema.js';

const notFound = (what: string) => new AppError('NOT_FOUND', `${what} no longer exists.`, HttpStatus.NOT_FOUND);
const conflict = (code: string, message: string) => new AppError(code, message, HttpStatus.CONFLICT);
const forbidden = (message: string) => new AppError('FORBIDDEN', message, HttpStatus.FORBIDDEN);

type Purchase = { date: string; supplier: string; billId: Types.ObjectId | null; billNumber: string };
type PurchasedItem = { name: string; quantity: number; unit: string; ratePaise: number };

/**
 * GodownsService keeps one godown per site: material bought in bulk and
 * issued to the houses on that site. Suppliers are paid from the godown; a
 * house carries the cost of what it was issued, at the latest purchase rate.
 * A godown is addressed by its site's ID.
 */
@Injectable()
export class GodownsService {
  constructor(
    @InjectConnection() private readonly connection: Connection,
    @InjectModel(Godown.name) private readonly godowns: Model<Godown>,
    @InjectModel(GodownItem.name) private readonly items: Model<GodownItem>,
    @InjectModel(GodownBill.name) private readonly bills: Model<GodownBill>,
    @InjectModel(GodownPayment.name) private readonly payments: Model<GodownPayment>,
    @InjectModel(StockIssue.name) private readonly issues: Model<StockIssue>,
    @InjectModel(Site.name) private readonly sites: Model<Site>,
    @InjectModel(Project.name) private readonly projects: Model<Project>,
    @InjectModel(Booking.name) private readonly bookings: Model<Booking>,
    private readonly files: FilesService,
    private readonly houses: ProjectsService,
  ) {}

  /** Every site's godown; a Site Incharge sees those of the sites they build on. */
  async list(me: UserDocument) {
    const siteIds = await this.visibleSites(me);
    const sites = await this.sites.find(siteIds ? { _id: { $in: siteIds } } : {}).sort({ name: 1 });
    return Promise.all(sites.map((site) => this.json(site._id, site.name, me)));
  }

  /** Bought by hand: added to the item of the same name and unit, or a new one. */
  async addPurchase(siteId: string, dto: SaveMaterialDto, me: UserDocument) {
    const site = await this.site(siteId);
    const purchase = { date: dto.date, supplier: dto.supplier ?? '', billId: null, billNumber: '' };
    await this.connection.transaction(async (session) => {
      await this.touch(site._id, session);
      await this.receive(site._id, [dto], purchase, session);
    });
    return this.json(site._id, site.name, me);
  }

  /**
   * Saves a reviewed supplier's bill and its items, together or not at all.
   * The same file, or the same bill number from the same supplier, is refused
   * unless [allowDuplicate] says to save it again.
   */
  async addBill(siteId: string, dto: AddMaterialBillDto, me: UserDocument) {
    const site = await this.site(siteId);
    const file = await this.files.findOrThrow(dto.fileId);
    const supplier = dto.supplier ?? '';
    const billNumber = dto.billNumber ?? '';

    if (!dto.allowDuplicate) {
      const same = (a: string, b: string) => a.trim().toLowerCase() === b.trim().toLowerCase();
      const earlier = (await this.bills.find({ siteId: site._id }).sort({ createdAt: 1 })).find(
        (bill) =>
          (file.sha256 && bill.fileSha256 === file.sha256) ||
          (billNumber && same(bill.billNumber, billNumber) && same(bill.supplier, supplier)),
      );
      if (earlier) {
        const scanned = (earlier as unknown as { createdAt?: Date }).createdAt ?? new Date();
        throw conflict('DUPLICATE_BILL', `This bill was already scanned on ${dayLabel(scanned)}.`);
      }
    }

    await this.connection.transaction(async (session) => {
      await this.touch(site._id, session);
      const [bill] = await this.bills.create(
        [{ siteId: site._id, fileId: file._id, fileSha256: file.sha256 ?? '', supplier, billNumber, date: dto.date }],
        { session },
      );
      await this.receive(site._id, dto.items, { date: dto.date, supplier, billId: bill._id, billNumber }, session);
    });
    return this.json(site._id, site.name, me);
  }

  /** Pays a supplier for an item, up to what its purchases cost. */
  async addPayment(siteId: string, dto: AddGodownPaymentDto, me: UserDocument) {
    const site = await this.site(siteId);
    await this.connection.transaction(async (session) => {
      // Payments at the same moment take turns, so together they cannot exceed what is due.
      await this.touch(site._id, session);
      const item = await this.items.findOne({ _id: dto.itemId, siteId: site._id }).session(session);
      if (!item) throw notFound('This godown item');
      const paid = await this.paidTowards(item._id, session);
      const due = item.purchasedPaise - paid;
      if (dto.amountPaise > due) throw conflict('MORE_THAN_DUE', `More than the ${rupees(due)} due.`);
      await this.payments.create(
        [{ ...dto, itemId: item._id, reference: dto.reference ?? '', siteId: site._id, createdBy: me._id }],
        { session },
      );
    });
    return this.json(site._id, site.name, me);
  }

  /**
   * Sends stock to a house on this site, charged at the latest purchase rate.
   * Never more than is in stock, even when two people issue at once.
   * Answers with the godown and the house, which both changed.
   */
  async issue(siteId: string, dto: IssueStockDto, me: UserDocument) {
    const site = await this.site(siteId);
    const project = await this.projects.findOne({ bookingId: dto.bookingId });
    if (!project) throw notFound('This house');
    if (me.role === UserRole.siteIncharge && !project.inchargeId?.equals(me._id)) {
      throw forbidden('This house is not assigned to you.');
    }
    const booking = await this.bookings.findById(project.bookingId);
    if (!booking?.siteId.equals(site._id)) {
      throw conflict('OTHER_SITE', "This house is on another site; use that site's godown.");
    }

    await this.connection.transaction(async (session) => {
      await this.touch(site._id, session);
      const item = await this.items.findOne({ _id: dto.itemId, siteId: site._id }).session(session);
      if (!item) throw notFound('This godown item');
      const stock = roundQuantity(item.purchased - item.issued);
      const quantity = roundQuantity(dto.quantity);
      if (quantity > stock) {
        throw conflict('NOT_ENOUGH_STOCK', `Only ${stock} ${item.unit} of ${item.name} is in the godown.`);
      }
      item.issued = roundQuantity(item.issued + quantity);
      await item.save({ session });
      await this.issues.create(
        [{
          siteId: site._id,
          itemId: item._id,
          projectId: project._id,
          bookingId: project.bookingId,
          name: item.name,
          unit: item.unit,
          quantity,
          ratePaise: item.ratePaise,
          amountPaise: amountOf(quantity, item.ratePaise),
          date: dto.date,
          note: dto.note ?? '',
          issuedById: me._id,
          issuedByName: me.name,
        }],
        { session },
      );
    });
    return {
      godown: await this.json(site._id, site.name, me),
      project: await this.houses.get(dto.bookingId, me),
    };
  }

  /**
   * Adds purchased items to the godown. An item already held (same name and
   * unit) has its quantity added and takes the new rate; either way the
   * purchase goes into its history.
   */
  private async receive(siteId: Types.ObjectId, items: PurchasedItem[], purchase: Purchase, session: ClientSession) {
    const existing = await this.items.find({ siteId }).session(session);
    const byKey = new Map(existing.map((item) => [materialKey(item.name, item.unit), item]));
    const changed = new Set<GodownItemDocument>();

    for (const bought of items) {
      const receipt = { ...purchase, quantity: bought.quantity, ratePaise: bought.ratePaise, addedAt: new Date() };
      const key = materialKey(bought.name, bought.unit);
      const item = byKey.get(key) ?? new this.items({ siteId, name: bought.name.trim(), unit: bought.unit.trim() });
      byKey.set(key, item);
      item.set({
        purchased: roundQuantity((item.purchased ?? 0) + bought.quantity),
        purchasedPaise: (item.purchasedPaise ?? 0) + amountOf(bought.quantity, bought.ratePaise),
        ratePaise: bought.ratePaise,
        date: purchase.date,
        supplier: purchase.supplier || item.supplier || '',
      });
      item.history.push(receipt);
      changed.add(item);
    }
    for (const item of changed) await item.save({ session });
  }

  /** Makes the site's godown on first use, and makes changes to it take turns. */
  private async touch(siteId: Types.ObjectId, session: ClientSession) {
    await this.godowns.updateOne({ siteId }, { $inc: { revision: 1 } }, { upsert: true, session });
  }

  private async paidTowards(itemId: Types.ObjectId, session?: ClientSession) {
    const payments = await this.payments.find({ itemId }).session(session ?? null);
    return payments.reduce((sum, payment) => sum + payment.amountPaise, 0);
  }

  private async site(siteId: string) {
    const site = isValidObjectId(siteId) ? await this.sites.findById(siteId) : null;
    if (!site) throw notFound('This site');
    return site;
  }

  /** Null for everyone; a Site Incharge's are the sites of the houses assigned to them. */
  private async visibleSites(me: UserDocument): Promise<Types.ObjectId[] | null> {
    if (me.role !== UserRole.siteIncharge) return null;
    const mine = await this.projects.find({ inchargeId: me._id }, { bookingId: 1 });
    const bookings = await this.bookings.find({ _id: { $in: mine.map((p) => p.bookingId) } }, { siteId: 1 });
    return bookings.map((booking) => booking.siteId);
  }

  /**
   * A godown as the app shows it. A Site Incharge sees the stock and what
   * went to their own houses; bills and supplier payments stay with managers.
   */
  private async json(siteId: Types.ObjectId, siteName: string, me: UserDocument) {
    const incharge = me.role === UserRole.siteIncharge;
    const mine: Types.ObjectId[] = incharge
      ? (await this.projects.find({ inchargeId: me._id })).map((p) => p._id)
      : [];
    const [items, bills, payments, issues] = await Promise.all([
      this.items.find({ siteId }).sort({ name: 1 }),
      incharge ? [] : this.bills.find({ siteId }).sort({ createdAt: 1 }),
      incharge ? [] : this.payments.find({ siteId }).sort({ createdAt: 1 }),
      incharge
        ? this.issues.find({ siteId, projectId: { $in: mine } }).sort({ createdAt: 1 })
        : this.issues.find({ siteId }).sort({ createdAt: 1 }),
    ]);
    const bookings = await this.bookings.find({ _id: { $in: issues.map((issue) => issue.bookingId) } });
    const files = await this.files.findMany(bills.map((bill) => bill.fileId));

    return {
      siteId: siteId.toString(),
      siteName,
      items: items.map((item) => ({
        id: item.id as string,
        name: item.name,
        unit: item.unit,
        purchased: item.purchased,
        issued: item.issued,
        stock: roundQuantity(item.purchased - item.issued),
        ratePaise: item.ratePaise,
        purchasedPaise: item.purchasedPaise,
        date: item.date,
        supplier: item.supplier,
        history: item.history.map((receipt) => ({
          id: receipt._id.toString(),
          date: receipt.date,
          quantity: receipt.quantity,
          ratePaise: receipt.ratePaise,
          supplier: receipt.supplier,
          billId: receipt.billId?.toString() ?? null,
          billNumber: receipt.billNumber,
          addedAt: receipt.addedAt.toISOString(),
        })),
      })),
      bills: bills.flatMap((bill) => {
        const file = files.get(bill.fileId.toString());
        return file
          ? [{
              id: bill.id as string,
              file: toFileJson(file),
              supplier: bill.supplier,
              billNumber: bill.billNumber,
              date: bill.date,
              scannedAt: ((bill as unknown as { createdAt?: Date }).createdAt ?? new Date()).toISOString(),
            }]
          : [];
      }),
      payments: payments.map((payment) => ({
        id: payment.id as string,
        itemId: payment.itemId.toString(),
        amountPaise: payment.amountPaise,
        date: payment.date,
        method: payment.method,
        reference: payment.reference,
        supplierId: payment.supplierId?.toString() ?? null,
        supplierPaymentId: payment.supplierPaymentId?.toString() ?? null,
      })),
      issues: issues.map((issue) => {
        const booking = bookings.find((b) => b._id.equals(issue.bookingId));
        return {
          id: issue.id as string,
          itemId: issue.itemId.toString(),
          bookingId: issue.bookingId.toString(),
          plotNumber: booking?.plotNumber ?? '',
          customerName: booking?.customer.name ?? '',
          name: issue.name,
          unit: issue.unit,
          quantity: issue.quantity,
          ratePaise: issue.ratePaise,
          amountPaise: issue.amountPaise,
          date: issue.date,
          note: issue.note,
          issuedBy: issue.issuedByName,
        };
      }),
    };
  }
}
