import { HttpStatus, Injectable, Logger } from '@nestjs/common';
import type { OnApplicationBootstrap } from '@nestjs/common';
import { InjectConnection, InjectModel } from '@nestjs/mongoose';
import { isValidObjectId, Types } from 'mongoose';
import type { ClientSession, Connection, Model } from 'mongoose';
import { Booking } from '../bookings/booking.schema.js';
import { AppError } from '../common/app-error.js';
import { rupees } from '../common/materials.js';
import { DailyWork, ExpensePayment, Project, Worker } from '../projects/project.schema.js';
import { ProjectsService } from '../projects/projects.service.js';
import { Site } from '../sites/site.schema.js';
import { UserRole } from '../users/user.schema.js';
import type { UserDocument } from '../users/user.schema.js';
import type { AddLabourPaymentDto, SaveAttendanceDto, SaveContractorDto, SaveWorkerDto } from './dto/labour.dto.js';
import { Attendance, Contractor, LabourLock, LabourPayment, LabourWorker, sheetTotal } from './labour.schema.js';
import type { AttendanceDocument } from './labour.schema.js';

const notFound = (what: string) => new AppError('NOT_FOUND', `${what} no longer exists.`, HttpStatus.NOT_FOUND);
const conflict = (code: string, message: string) => new AppError(code, message, HttpStatus.CONFLICT);
const forbidden = (message: string) => new AppError('FORBIDDEN', message, HttpStatus.FORBIDDEN);
const invalid = (message: string) => new AppError('VALIDATION_FAILED', message, HttpStatus.BAD_REQUEST);

/**
 * LabourService keeps the company's in-house workers and labour contractors,
 * and the attendance marked for them site by site. A sheet's cost is shared
 * equally by the houses it names. Wages are paid from here, never more than
 * attendance has earned; a house only carries the cost.
 */
@Injectable()
export class LabourService implements OnApplicationBootstrap {
  private readonly logger = new Logger(LabourService.name);

  constructor(
    @InjectConnection() private readonly connection: Connection,
    @InjectModel(LabourWorker.name) private readonly workers: Model<LabourWorker>,
    @InjectModel(Contractor.name) private readonly contractors: Model<Contractor>,
    @InjectModel(Attendance.name) private readonly attendance: Model<Attendance>,
    @InjectModel(LabourPayment.name) private readonly payments: Model<LabourPayment>,
    @InjectModel(LabourLock.name) private readonly lock: Model<LabourLock>,
    @InjectModel(Site.name) private readonly sites: Model<Site>,
    @InjectModel(Project.name) private readonly projects: Model<Project>,
    @InjectModel(Booking.name) private readonly bookings: Model<Booking>,
    @InjectModel(Worker.name) private readonly legacyWorkers: Model<Worker>,
    @InjectModel(DailyWork.name) private readonly dailyWork: Model<DailyWork>,
    @InjectModel(ExpensePayment.name) private readonly expenses: Model<ExpensePayment>,
    private readonly houses: ProjectsService,
  ) {}

  async onApplicationBootstrap() {
    try {
      await this.moveLegacyLabour();
    } catch (error) {
      this.logger.error(`Moving the old per-house workers failed: ${String(error)}`);
    }
  }

  /** Everything this user may see: managers all of it; a Site Incharge the people and their sites' sheets. */
  async list(me: UserDocument) {
    const incharge = me.role === UserRole.siteIncharge;
    const sites = incharge ? await this.inchargeSites(me) : null;
    const [workers, contractors, attendance, payments] = await Promise.all([
      this.workers.find().sort({ name: 1 }),
      this.contractors.find().sort({ name: 1 }),
      this.attendance.find(sites ? { siteId: { $in: sites } } : {}).sort({ date: -1, createdAt: -1 }),
      incharge ? [] : this.payments.find().sort({ createdAt: 1 }),
    ]);
    const bookings = await this.bookings.find({ _id: { $in: attendance.flatMap((sheet) => sheet.bookingIds) } });

    return {
      workers: workers.map((w) => ({
        id: w.id as string,
        name: w.name,
        trade: w.trade,
        dailyWagePaise: w.dailyWagePaise,
        phone: w.phone,
        active: w.active,
      })),
      contractors: contractors.map((c) => ({
        id: c.id as string,
        name: c.name,
        phone: c.phone,
        work: c.work,
        active: c.active,
      })),
      attendance: attendance.map((sheet) => ({
        id: sheet.id as string,
        siteId: sheet.siteId.toString(),
        siteName: sheet.siteName,
        date: sheet.date,
        houses: sheet.bookingIds.map((id) => {
          const booking = bookings.find((b) => b._id.equals(id));
          return { bookingId: id.toString(), plotNumber: booking?.plotNumber ?? '', customerName: booking?.customer.name ?? '' };
        }),
        workers: sheet.workers.map((w) => ({
          workerId: w.workerId.toString(),
          name: w.name,
          trade: w.trade,
          wagePaise: w.wagePaise,
        })),
        crews: sheet.crews.map((c) => ({
          contractorId: c.contractorId.toString(),
          name: c.name,
          members: c.members,
          amountPaise: c.amountPaise,
        })),
        totalPaise: sheetTotal(sheet),
        note: sheet.note,
        markedBy: sheet.markedByName,
      })),
      payments: payments.map((p) => ({
        id: p.id as string,
        kind: p.kind,
        targetId: p.targetId.toString(),
        amountPaise: p.amountPaise,
        date: p.date,
        method: p.method,
        reference: p.reference,
      })),
    };
  }

  // Masters

  async addWorker(dto: SaveWorkerDto, me: UserDocument) {
    await this.workers.create({ ...dto, phone: dto.phone ?? '', active: dto.active ?? true });
    return this.list(me);
  }

  /** A new day amount counts from the next attendance; days already marked keep theirs. */
  async updateWorker(id: string, dto: SaveWorkerDto, me: UserDocument) {
    const worker = isValidObjectId(id) ? await this.workers.findById(id) : null;
    if (!worker) throw notFound('This worker');
    worker.set({ ...dto, phone: dto.phone ?? '', active: dto.active ?? worker.active });
    await worker.save();
    return this.list(me);
  }

  async addContractor(dto: SaveContractorDto, me: UserDocument) {
    await this.contractors.create({ ...dto, phone: dto.phone ?? '', work: dto.work ?? '', active: dto.active ?? true });
    return this.list(me);
  }

  async updateContractor(id: string, dto: SaveContractorDto, me: UserDocument) {
    const contractor = isValidObjectId(id) ? await this.contractors.findById(id) : null;
    if (!contractor) throw notFound('This contractor');
    contractor.set({ ...dto, phone: dto.phone ?? '', work: dto.work ?? '', active: dto.active ?? contractor.active });
    await contractor.save();
    return this.list(me);
  }

  // Attendance

  /**
   * Marks a sheet, or changes sheet [id]. A Site Incharge marks only their
   * own houses. Answers with the labour lists and every house whose cost
   * changed.
   */
  async saveAttendance(id: string | null, dto: SaveAttendanceDto, me: UserDocument) {
    const site = isValidObjectId(dto.siteId) ? await this.sites.findById(dto.siteId) : null;
    if (!site) throw notFound('This site');
    const bookingIds = [...new Set(dto.bookingIds)].map((b) => new Types.ObjectId(b));
    await this.checkHouses(site._id, bookingIds, me);

    const workerIds = [...new Set(dto.workerIds)];
    if (workerIds.length === 0 && dto.crews.length === 0) {
      throw invalid('Mark at least one worker or contractor present.');
    }
    const contractorIds = dto.crews.map((c) => c.contractorId);
    if (new Set(contractorIds).size !== contractorIds.length) throw invalid('Add each contractor once.');

    let housesBefore: Types.ObjectId[] = [];
    await this.connection.transaction(async (session) => {
      await this.takeTurn(session);
      const before = id ? (isValidObjectId(id) ? await this.attendance.findById(id).session(session) : null) : null;
      if (id && !before) throw notFound('This attendance');
      if (before) {
        if (!before.siteId.equals(site._id)) throw conflict('OTHER_SITE', 'Attendance stays with its site.');
        await this.checkHouses(site._id, before.bookingIds, me);
        housesBefore = [...before.bookingIds];
      }
      const peopleBefore = before ? this.peopleOn(before) : [];

      // Days already marked keep the amount they had; new ones take today's.
      const kept = new Map(before?.workers.map((w) => [w.workerId.toString(), w]) ?? []);
      const found = await this.workers.find({ _id: { $in: workerIds } }).session(session);
      const workers = workerIds.map((workerId) => {
        const old = kept.get(workerId);
        if (old) return { workerId: old.workerId, name: old.name, trade: old.trade, wagePaise: old.wagePaise };
        const worker = found.find((w) => w.id === workerId);
        if (!worker?.active) throw conflict('UNKNOWN_WORKER', 'A selected worker is no longer on the books.');
        return { workerId: worker._id, name: worker.name, trade: worker.trade, wagePaise: worker.dailyWagePaise };
      });

      const contractors = await this.contractors.find({ _id: { $in: contractorIds } }).session(session);
      const crews = dto.crews.map((crew) => {
        const contractor = contractors.find((c) => c.id === crew.contractorId);
        if (!contractor) throw conflict('UNKNOWN_CONTRACTOR', 'A selected contractor is no longer on the books.');
        return { contractorId: contractor._id, name: contractor.name, members: crew.members, amountPaise: crew.amountPaise };
      });

      // A worker is present at one place a day.
      const elsewhere = await this.attendance
        .find({ date: dto.date, _id: { $ne: before?._id ?? null }, 'workers.workerId': { $in: workers.map((w) => w.workerId) } })
        .session(session);
      for (const sheet of elsewhere) {
        const busy = sheet.workers.find((w) => workers.some((mine) => mine.workerId.equals(w.workerId)));
        if (busy) {
          throw conflict('WORKER_BUSY', `${busy.name} is already marked present at ${sheet.siteName} on this day.`);
        }
      }

      const fields = {
        siteId: site._id,
        siteName: site.name,
        date: dto.date,
        bookingIds,
        workers,
        crews,
        note: dto.note ?? '',
      };
      if (before) {
        before.set(fields);
        await before.save({ session });
      } else {
        await this.attendance.create([{ ...fields, markedById: me._id, markedByName: me.name }], { session });
      }
      await this.checkStillEarned(peopleBefore, session);
    });
    return this.withHouses(me, bookingIds, housesBefore);
  }

  async deleteAttendance(id: string, me: UserDocument) {
    let houses: Types.ObjectId[] = [];
    await this.connection.transaction(async (session) => {
      await this.takeTurn(session);
      const sheet = isValidObjectId(id) ? await this.attendance.findById(id).session(session) : null;
      if (!sheet) throw notFound('This attendance');
      await this.checkHouses(sheet.siteId, sheet.bookingIds, me);
      houses = sheet.bookingIds;
      await sheet.deleteOne({ session });
      await this.checkStillEarned(this.peopleOn(sheet), session);
    });
    return this.withHouses(me, houses, []);
  }

  // Payments

  /** Pays a worker or contractor, up to what their attendance earned. */
  async addPayment(dto: AddLabourPaymentDto, me: UserDocument) {
    const targetId = new Types.ObjectId(dto.targetId);
    await this.connection.transaction(async (session) => {
      await this.takeTurn(session);
      const exists = dto.kind === 'worker'
        ? await this.workers.exists({ _id: targetId }).session(session)
        : await this.contractors.exists({ _id: targetId }).session(session);
      if (!exists) throw notFound(dto.kind === 'worker' ? 'This worker' : 'This contractor');
      const due = (await this.earned(dto.kind, targetId, session)) - (await this.paid(targetId, session));
      if (dto.amountPaise > due) throw conflict('MORE_THAN_DUE', `More than the ${rupees(due)} due.`);
      await this.payments.create(
        [{ ...dto, targetId, reference: dto.reference ?? '', createdBy: me._id }],
        { session },
      );
    });
    return this.list(me);
  }

  /** Changing or removing a sheet cannot leave anyone paid more than they earned. */
  private peopleOn(sheet: AttendanceDocument) {
    return [
      ...sheet.workers.map((w) => ({ kind: 'worker', id: w.workerId, name: w.name })),
      ...sheet.crews.map((c) => ({ kind: 'contractor', id: c.contractorId, name: c.name })),
    ];
  }

  private async checkStillEarned(people: { kind: string; id: Types.ObjectId; name: string }[], session: ClientSession) {
    for (const person of people) {
      const paid = await this.paid(person.id, session);
      if (paid > (await this.earned(person.kind, person.id, session))) {
        throw conflict('BELOW_PAID', `${rupees(paid)} is already paid to ${person.name}.`);
      }
    }
  }

  private async earned(kind: string, id: Types.ObjectId, session: ClientSession) {
    if (kind === 'worker') {
      const sheets = await this.attendance.find({ 'workers.workerId': id }).session(session);
      return sheets.reduce((sum, s) => sum + s.workers.filter((w) => w.workerId.equals(id)).reduce((a, w) => a + w.wagePaise, 0), 0);
    }
    const sheets = await this.attendance.find({ 'crews.contractorId': id }).session(session);
    return sheets.reduce((sum, s) => sum + s.crews.filter((c) => c.contractorId.equals(id)).reduce((a, c) => a + c.amountPaise, 0), 0);
  }

  private async paid(id: Types.ObjectId, session: ClientSession) {
    const payments = await this.payments.find({ targetId: id }).session(session);
    return payments.reduce((sum, p) => sum + p.amountPaise, 0);
  }

  /** Attendance and payments take turns, so checks across sheets hold. */
  private async takeTurn(session: ClientSession) {
    await this.lock.updateOne({ key: 'labour' }, { $inc: { revision: 1 } }, { upsert: true, session });
  }

  /** The houses are under construction on [siteId]; a Site Incharge's own. */
  private async checkHouses(siteId: Types.ObjectId, bookingIds: Types.ObjectId[], me: UserDocument) {
    const projects = await this.projects.find({ bookingId: { $in: bookingIds } });
    if (projects.length !== bookingIds.length) throw notFound('A selected house');
    if (me.role === UserRole.siteIncharge && projects.some((p) => !p.inchargeId?.equals(me._id))) {
      throw forbidden('This house is not assigned to you.');
    }
    const onSite = await this.bookings.countDocuments({ _id: { $in: bookingIds }, siteId });
    if (onSite !== bookingIds.length) throw conflict('OTHER_SITE', 'Every house must be on the same site.');
  }

  private async withHouses(me: UserDocument, now: Types.ObjectId[], before: Types.ObjectId[]) {
    const ids = [...new Set([...now, ...before].map(String))];
    const projects = [];
    for (const id of ids) {
      try {
        projects.push(await this.houses.get(id, me));
      } catch {
        // A house this user cannot see stays as it is in their app.
      }
    }
    return { labour: await this.list(me), projects };
  }

  private async inchargeSites(me: UserDocument) {
    const mine = await this.projects.find({ inchargeId: me._id });
    const bookings = await this.bookings.find({ _id: { $in: mine.map((p) => p.bookingId) } });
    return bookings.map((b) => b.siteId);
  }

  /**
   * Houses used to keep their own workers, attendance and wage payments.
   * Their workers join the company's books (the same name and phone once),
   * each day's attendance becomes a sheet for that house, and the wages
   * paid move with them. Runs at start-up; does nothing once moved.
   */
  async moveLegacyLabour() {
    const legacy = await this.legacyWorkers.find({ migratedTo: null });
    const days = await this.dailyWork.find({ labourMoved: { $ne: true }, 'workerIds.0': { $exists: true } });
    const paid = await this.expenses.find({ kind: 'worker' });
    if (legacy.length === 0 && days.length === 0 && paid.length === 0) return;

    await this.connection.transaction(async (session) => {
      const key = (name: string, phone: string) => `${name.trim().toLowerCase()}|${phone.replace(/\D/g, '')}`;
      const books = new Map((await this.workers.find().session(session)).map((w) => [key(w.name, w.phone), w]));

      // Old worker id → the worker on the books, and their old day amount.
      const moved = new Map<string, { id: Types.ObjectId; name: string; trade: string; wagePaise: number }>();
      const everyLegacy = await this.legacyWorkers.find().session(session);
      for (const old of everyLegacy) {
        let worker = old.migratedTo ? await this.workers.findById(old.migratedTo).session(session) : books.get(key(old.name, old.phone));
        if (!worker) {
          [worker] = await this.workers.create(
            [{ name: old.name, trade: old.trade, dailyWagePaise: old.dailyWagePaise, phone: old.phone, active: true }],
            { session },
          );
          books.set(key(old.name, old.phone), worker);
        }
        moved.set(old.id as string, { id: worker._id, name: worker.name, trade: old.trade, wagePaise: old.dailyWagePaise });
        if (!old.migratedTo) await this.legacyWorkers.updateOne({ _id: old._id }, { migratedTo: worker._id }, { session });
      }

      const projects = await this.projects.find({ _id: { $in: [...days, ...paid].map((d) => d.projectId) } }).session(session);
      const bookings = await this.bookings.find({ _id: { $in: projects.map((p) => p.bookingId) } }).session(session);
      const sites = await this.sites.find({ _id: { $in: bookings.map((b) => b.siteId) } }).session(session);

      for (const day of days) {
        const project = projects.find((p) => p._id.equals(day.projectId));
        const booking = bookings.find((b) => project?.bookingId.equals(b._id));
        const workers = day.workerIds.flatMap((id) => {
          const worker = moved.get(id.toString());
          return worker ? [{ workerId: worker.id, name: worker.name, trade: worker.trade, wagePaise: worker.wagePaise }] : [];
        });
        if (booking && workers.length > 0) {
          await this.attendance.create(
            [{
              siteId: booking.siteId,
              siteName: sites.find((s) => s._id.equals(booking.siteId))?.name ?? booking.siteName,
              date: day.date,
              bookingIds: [booking._id],
              workers,
              crews: [],
              note: day.description,
              markedById: day.updatedById,
              markedByName: day.updatedByName,
            }],
            { session },
          );
        }
        await this.dailyWork.updateOne({ _id: day._id }, { labourMoved: true }, { session });
      }

      for (const payment of paid) {
        const worker = moved.get(payment.targetId.toString());
        if (worker) {
          await this.payments.create(
            [{
              kind: 'worker',
              targetId: worker.id,
              amountPaise: payment.amountPaise,
              date: payment.date,
              method: payment.method,
              reference: payment.reference,
              createdBy: payment.createdBy,
            }],
            { session },
          );
        }
        await this.expenses.deleteOne({ _id: payment._id }, { session });
      }
    });
    this.logger.log(`Moved ${legacy.length} workers, ${days.length} days and ${paid.length} wage payments to the labour books.`);
  }
}
