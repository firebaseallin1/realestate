import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { Booking, BookingSchema } from '../bookings/booking.schema.js';
import { FilesModule } from '../files/files.module.js';
import { Project, ProjectSchema } from '../projects/project.schema.js';
import { ProjectsModule } from '../projects/projects.module.js';
import { Site, SiteSchema } from '../sites/site.schema.js';
import {
  Godown,
  GodownBill,
  GodownBillSchema,
  GodownItem,
  GodownItemSchema,
  GodownPayment,
  GodownPaymentSchema,
  GodownSchema,
  StockIssue,
  StockIssueSchema,
} from './godown.schema.js';
import { GodownsController } from './godowns.controller.js';
import { GodownsService } from './godowns.service.js';

@Module({
  imports: [
    FilesModule,
    ProjectsModule,
    MongooseModule.forFeature([
      { name: Godown.name, schema: GodownSchema },
      { name: GodownItem.name, schema: GodownItemSchema },
      { name: GodownBill.name, schema: GodownBillSchema },
      { name: GodownPayment.name, schema: GodownPaymentSchema },
      { name: StockIssue.name, schema: StockIssueSchema },
      { name: Site.name, schema: SiteSchema },
      { name: Project.name, schema: ProjectSchema },
      { name: Booking.name, schema: BookingSchema },
    ]),
  ],
  controllers: [GodownsController],
  providers: [GodownsService],
})
export class GodownsModule {}
