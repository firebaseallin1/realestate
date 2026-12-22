import { HttpStatus, Injectable } from '@nestjs/common';
import { InjectConnection, InjectModel } from '@nestjs/mongoose';
import { isValidObjectId, Types } from 'mongoose';
import type { ClientSession, Connection, Model } from 'mongoose';
import { AppError } from '../common/app-error.js';
import { amountOf, rupees } from '../common/materials.js';
import { Godown, GodownItem, GodownPayment } from '../godowns/godown.schema.js';
import { ExpensePayment, Material, Project } from '../projects/project.schema.js';
import type { UserDocument } from '../users/user.schema.js';
import type { PaySupplierDto, SaveSupplierDto } from './dto/supplier.dto.js';
import { fitLines, supplierKey, unpaidLines } from './supplier-dues.js';
import type { Line } from './supplier-dues.js';
import { Supplier, SupplierPayment } from './supplier.schema.js';
import type { SupplierDocument } from './supplier.schema.js';

const notFound = () => new AppError('NOT_FOUND', 'This supplier no longer exists.', HttpStatus.NOT_FOUND);
const conflict = (code: string, message: string) => new AppError(code, message, HttpStatus.CONFLICT);

/** A godown item or house material, with what each supplier on it is still owed. */
type Payable = {
  kind: 'godown' | 'material';
  id: Types.ObjectId;
  /** The godown's site, or the house's project. */
  parentId: Types.ObjectId;
  lines: Line[];
  unpaid: number[];
};

/**
 * SuppliersService keeps the material suppliers and pays them from one
 * place. A payment goes to the supplier's opening balance first, then to
 * their unpaid godown items and house materials, oldest first, each part
 * recorded on that item as it would be when paid there.
 */
@Injectable()
export class SuppliersService {
  constructor(
    @InjectConnection() private readonly connection: Connection,
    @InjectModel(Supplier.name) private readonly suppliers: Model<Supplier>,
    @InjectModel(SupplierPayment.name) private readonly payments: Model<SupplierPayment>,
    @InjectModel(Godown.name) private readonly godowns: Model<Godown>,
    @InjectModel(GodownItem.name) private readonly items: Model<GodownItem>,
    @InjectModel(GodownPayment.name) private readonly godownPayments: Model<GodownPayment>,
    @InjectModel(Project.name) private readonly projects: Model<Project>,
    @InjectModel(Material.name) private readonly materials: Model<Material>,
    @InjectModel(ExpensePayment.name) private readonly expenses: Model<ExpensePayment>,
  ) {}

  async list() {
    const [suppliers, payments] = await Promise.all([
      this.suppliers.find().sort({ name: 1 }),
      this.payments.find().sort({ createdAt: 1 }),
    ]);
    return {
      suppliers: suppliers.map((s) => ({
        id: s.id as string,
        name: s.name,
        phone: s.phone,
        gstin: s.gstin,
        supplies: s.supplies,
        openingBalancePaise: s.openingBalancePaise,
        aliases: s.aliases,
        active: s.active,
      })),
      payments: payments.map((p) => ({
        id: p.id as string,
        supplierId: p.supplierId.toString(),
        amountPaise: p.amountPaise,
        openingPaise: p.openingPaise,
        date: p.date,
        method: p.method,
        reference: p.reference,
        paidBy: p.createdByName,
      })),
    };
  }

  async create(dto: SaveSupplierDto) {
    const fields = await this.fields(dto, null);
    await this.suppliers.create(fields);
    return this.list();
  }

  /** The opening balance cannot drop below what was already paid towards it. */
  async update(id: string, dto: SaveSupplierDto) {
    const supplier = await this.find(id);
    const fields = await this.fields(dto, supplier);
    const openingPaid = await this.openingPaid(supplier._id);
    if (fields.openingBalancePaise < openingPaid) {
      throw conflict('BELOW_PAID', `${rupees(openingPaid)} of the opening balance is already paid.`);
    }
    supplier.set(fields);
    await supplier.save();
    return this.list();
  }

  /** Pays [amountPaise]: the opening balance first, then the oldest unpaid purchases. */
  async pay(id: string, dto: PaySupplierDto, me: UserDocument) {
    await this.connection.transaction(async (session) => {
      const supplier = await this.find(id, session);
      // Payments to this supplier at the same moment take turns.
      await this.suppliers.updateOne({ _id: supplier._id }, { $inc: { revision: 1 } }, { session });

      const all = await this.suppliers.find().session(session);
      const keys = new Map(all.map((s) => [s.id as string, keysOf(s)]));
      const mine = keys.get(supplier.id as string)!;
      const payables = await this.payables(session, (supplierId) => keys.get(supplierId) ?? new Set());

      const openingDue = supplier.openingBalancePaise - (await this.openingPaid(supplier._id, session));
      const owed = payables
        .map((p) => ({ payable: p, due: p.lines.reduce((sum, line, i) => sum + (mine.has(line.key) ? p.unpaid[i] : 0), 0) }))
        .filter((o) => o.due > 0)
        .sort((a, b) => firstUnpaid(a.payable, mine).localeCompare(firstUnpaid(b.payable, mine)));
      const due = openingDue + owed.reduce((sum, o) => sum + o.due, 0);
      if (dto.amountPaise > due) {
        throw conflict('MORE_THAN_DUE', due === 0 ? `Nothing is due to ${supplier.name}.` : `More than the ${rupees(due)} due.`);
      }

      let left = dto.amountPaise;
      const openingPaise = Math.min(left, openingDue);
      left -= openingPaise;
      const [payment] = await this.payments.create(
        [{
          supplierId: supplier._id,
          amountPaise: dto.amountPaise,
          openingPaise,
          date: dto.date,
          method: dto.method,
          reference: dto.reference ?? '',
          createdBy: me._id,
          createdByName: me.name,
        }],
        { session },
      );
      const part = {
        date: dto.date,
        method: dto.method,
        reference: dto.reference ?? '',
        createdBy: me._id,
        supplierId: supplier._id,
        supplierPaymentId: payment._id,
      };
      for (const { payable, due: itemDue } of owed) {
        if (left === 0) break;
        const amountPaise = Math.min(left, itemDue);
        left -= amountPaise;
        // Touching the godown or house makes payments made there take turns with this one.
        if (payable.kind === 'godown') {
          await this.godowns.updateOne({ siteId: payable.parentId }, { $inc: { revision: 1 } }, { upsert: true, session });
          await this.godownPayments.create([{ ...part, siteId: payable.parentId, itemId: payable.id, amountPaise }], { session });
        } else {
          await this.projects.updateOne({ _id: payable.parentId }, { $inc: { revision: 1 } }, { session });
          await this.expenses.create(
            [{ ...part, projectId: payable.parentId, kind: 'material', targetId: payable.id, amountPaise }],
            { session },
          );
        }
      }
    });
    return this.list();
  }

  /** Every godown item and house material, with what is unpaid on each delivery. */
  private async payables(session: ClientSession, keysOf: (supplierId: string) => Set<string>): Promise<Payable[]> {
    const [items, godownPayments, materials, expenses] = await Promise.all([
      this.items.find().session(session),
      this.godownPayments.find().session(session),
      this.materials.find().session(session),
      this.expenses.find({ kind: 'material' }).session(session),
    ]);
    const paidOn = (rows: { amountPaise: number; supplierId: Types.ObjectId | null }[]) =>
      rows.map((row) => ({ amountPaise: row.amountPaise, supplierId: row.supplierId?.toString() ?? null }));

    const result: Payable[] = [];
    for (const item of items) {
      const lines = fitLines(
        item.history.map((r) => ({ key: supplierKey(r.supplier), amountPaise: amountOf(r.quantity, r.ratePaise), date: r.date })),
        item.purchasedPaise,
      );
      const paid = paidOn(godownPayments.filter((p) => p.itemId.equals(item._id)));
      result.push({ kind: 'godown', id: item._id, parentId: item.siteId, lines, unpaid: unpaidLines(lines, paid, keysOf) });
    }
    for (const material of materials) {
      const receipts = material.history.length > 0
        ? material.history.map((r) => ({ key: supplierKey(r.supplier), amountPaise: amountOf(r.quantity, r.ratePaise), date: r.date }))
        : [{ key: supplierKey(material.supplier), amountPaise: material.amountPaise, date: material.date }];
      const lines = fitLines(receipts, material.amountPaise);
      const paid = paidOn(expenses.filter((p) => p.targetId.equals(material._id)));
      result.push({ kind: 'material', id: material._id, parentId: material.projectId, lines, unpaid: unpaidLines(lines, paid, keysOf) });
    }
    return result;
  }

  private async openingPaid(supplierId: Types.ObjectId, session?: ClientSession) {
    const rows = await this.payments.find({ supplierId }).session(session ?? null);
    return rows.reduce((sum, row) => sum + row.openingPaise, 0);
  }

  /** The saved fields; a name or alias already another supplier's is refused. */
  private async fields(dto: SaveSupplierDto, current: SupplierDocument | null) {
    // A renamed supplier keeps the purchases typed with the old name.
    const renamed = current && supplierKey(current.name) !== supplierKey(dto.name) ? [supplierKey(current.name)] : [];
    const aliases = [...new Set([...(dto.aliases ?? current?.aliases ?? []), ...renamed].map(supplierKey).filter(Boolean))]
      .filter((alias) => alias !== supplierKey(dto.name));
    const mine = new Set([supplierKey(dto.name), ...aliases]);
    const others = await this.suppliers.find(current ? { _id: { $ne: current._id } } : {});
    for (const other of others) {
      if ([...keysOf(other)].some((key) => mine.has(key))) {
        throw conflict('DUPLICATE_SUPPLIER', `${other.name} already has this name.`);
      }
    }
    return {
      name: dto.name,
      phone: dto.phone ?? current?.phone ?? '',
      gstin: dto.gstin ?? current?.gstin ?? '',
      supplies: dto.supplies ?? current?.supplies ?? '',
      openingBalancePaise: dto.openingBalancePaise ?? current?.openingBalancePaise ?? 0,
      aliases,
      active: dto.active ?? current?.active ?? true,
    };
  }

  private async find(id: string, session?: ClientSession) {
    const supplier = isValidObjectId(id) ? await this.suppliers.findById(id).session(session ?? null) : null;
    if (!supplier) throw notFound();
    return supplier;
  }
}

/** The names a supplier's purchases may be typed with, as keys. */
function keysOf(supplier: SupplierDocument) {
  return new Set([supplierKey(supplier.name), ...supplier.aliases]);
}

/** The day of the payable's oldest delivery still unpaid to [keys]. */
function firstUnpaid(payable: Payable, keys: Set<string>) {
  const index = payable.lines.findIndex((line, i) => keys.has(line.key) && payable.unpaid[i] > 0);
  return index === -1 ? '9999' : payable.lines[index].date;
}
