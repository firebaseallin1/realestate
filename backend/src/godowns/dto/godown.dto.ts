import { Transform } from 'class-transformer';
import { IsIn, IsInt, IsMongoId, IsNumber, IsOptional, IsString, MaxLength, Min } from 'class-validator';
import { PAYMENT_METHODS } from '../../bookings/booking.schema.js';
import { IsDay, trim } from '../../common/validators.js';

// Purchases reuse the house's SaveMaterialDto and AddMaterialBillDto.
export { AddMaterialBillDto, SaveMaterialDto } from '../../projects/dto/project.dto.js';

export class IssueStockDto {
  @IsMongoId()
  itemId: string;

  /** The house's booking, as the app addresses a project. */
  @IsMongoId()
  bookingId: string;

  @IsNumber()
  @Min(0.001, { message: 'Enter the quantity to issue.' })
  quantity: number;

  @IsDay()
  date: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(300)
  note?: string;
}

export class AddGodownPaymentDto {
  @IsMongoId()
  itemId: string;

  @IsInt()
  @Min(1, { message: 'Enter the amount paid.' })
  amountPaise: number;

  @IsDay()
  date: string;

  @IsIn(PAYMENT_METHODS)
  method: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(100)
  reference?: string;
}
