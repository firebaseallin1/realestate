import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { Booking, BookingSchema } from '../bookings/booking.schema.js';
import {
  DailyWork,
  DailyWorkSchema,
  ExpensePayment,
  ExpensePaymentSchema,
  Project,
  ProjectSchema,
  Worker,
  WorkerSchema,
} from '../projects/project.schema.js';
import { ProjectsModule } from '../projects/projects.module.js';
import { Site, SiteSchema } from '../sites/site.schema.js';
import { LabourController } from './labour.controller.js';
import {
  Attendance,
  AttendanceSchema,
  Contractor,
  ContractorSchema,
  LabourLock,
  LabourLockSchema,
  LabourPayment,
  LabourPaymentSchema,
  LabourWorker,
  LabourWorkerSchema,
} from './labour.schema.js';
import { LabourService } from './labour.service.js';

@Module({
  imports: [
    ProjectsModule,
    MongooseModule.forFeature([
      { name: LabourWorker.name, schema: LabourWorkerSchema },
      { name: Contractor.name, schema: ContractorSchema },
      { name: Attendance.name, schema: AttendanceSchema },
      { name: LabourPayment.name, schema: LabourPaymentSchema },
      { name: LabourLock.name, schema: LabourLockSchema },
      { name: Site.name, schema: SiteSchema },
      { name: Project.name, schema: ProjectSchema },
      { name: Booking.name, schema: BookingSchema },
      { name: Worker.name, schema: WorkerSchema },
      { name: DailyWork.name, schema: DailyWorkSchema },
      { name: ExpensePayment.name, schema: ExpensePaymentSchema },
    ]),
  ],
  controllers: [LabourController],
  providers: [LabourService],
  exports: [LabourService],
})
export class LabourModule {}
