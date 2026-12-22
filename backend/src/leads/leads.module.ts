import { Module } from '@nestjs/common';
import { MongooseModule } from '@nestjs/mongoose';
import { CustomersModule } from '../customers/customers.module.js';
import { Site, SiteSchema } from '../sites/site.schema.js';
import { EnquiryController } from './enquiry.controller.js';
import { EnquiryLink, EnquiryLinkSchema } from './enquiry-link.schema.js';
import { EnquiryService } from './enquiry.service.js';
import { Lead, LeadSchema } from './lead.schema.js';
import { LeadsController } from './leads.controller.js';
import { LeadsService } from './leads.service.js';

@Module({
  imports: [
    CustomersModule,
    MongooseModule.forFeature([
      { name: Lead.name, schema: LeadSchema },
      { name: Site.name, schema: SiteSchema },
      { name: EnquiryLink.name, schema: EnquiryLinkSchema },
    ]),
  ],
  controllers: [LeadsController, EnquiryController],
  providers: [LeadsService, EnquiryService],
})
export class LeadsModule {}
