import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { Booking, BookingSchema } from '../bookings/booking.schema.js';
import { FilesModule } from '../files/files.module.js';
import { StockIssue, StockIssueSchema } from '../godowns/godown.schema.js';
import { Attendance, AttendanceSchema } from '../labour/labour.schema.js';
import { User, UserSchema } from '../users/user.schema.js';
import {
  DailyWork,
  DailyWorkSchema,
  ExpensePayment,
  ExpensePaymentSchema,
  Material,
  MaterialBill,
  MaterialBillSchema,
  MaterialSchema,
  Project,
  ProjectSchema,
} from './project.schema.js';
import { ProjectsController } from './projects.controller.js';
import { ProjectsService } from './projects.service.js';

@Module({
  imports: [
    FilesModule,
    MongooseModule.forFeature([
      { name: Project.name, schema: ProjectSchema },
      { name: DailyWork.name, schema: DailyWorkSchema },
      { name: MaterialBill.name, schema: MaterialBillSchema },
      { name: Material.name, schema: MaterialSchema },
      { name: ExpensePayment.name, schema: ExpensePaymentSchema },
      { name: Booking.name, schema: BookingSchema },
      { name: User.name, schema: UserSchema },
      { name: StockIssue.name, schema: StockIssueSchema },
      { name: Attendance.name, schema: AttendanceSchema },
    ]),
  ],
  controllers: [ProjectsController],
  providers: [ProjectsService],
  exports: [ProjectsService],
})
export class ProjectsModule {}
