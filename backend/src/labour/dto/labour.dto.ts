import { Transform, Type } from 'class-transformer';
import {
  ArrayMaxSize,
  ArrayMinSize,
  IsArray,
  IsBoolean,
  IsIn,
  IsInt,
  IsMongoId,
  IsNotEmpty,
  IsOptional,
  IsString,
  Max,
  MaxLength,
  Min,
  ValidateNested,
} from 'class-validator';
import { PAYMENT_METHODS } from '../../bookings/booking.schema.js';
import { IsDay, trim } from '../../common/validators.js';
import { WORKER_TRADES } from '../../projects/project.schema.js';
import { LABOUR_KINDS } from '../labour.schema.js';

export class SaveWorkerDto {
  @Transform(trim)
  @IsString()
  @IsNotEmpty({ message: "Please enter the worker's name." })
  @MaxLength(100)
  name: string;

  @IsIn(WORKER_TRADES)
  trade: string;

  @IsInt()
  @Min(1, { message: 'Enter the day amount.' })
  dailyWagePaise: number;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(30)
  phone?: string;

  @IsOptional()
  @IsBoolean()
  active?: boolean;
}

export class SaveContractorDto {
  @Transform(trim)
  @IsString()
  @IsNotEmpty({ message: "Please enter the contractor's name." })
  @MaxLength(100)
  name: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(30)
  phone?: string;

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(100)
  work?: string;

  @IsOptional()
  @IsBoolean()
  active?: boolean;
}

class CrewDto {
  @IsMongoId()
  contractorId: string;

  @IsInt()
  @Min(1, { message: 'Enter how many members came.' })
  @Max(1000)
  members: number;

  @IsInt()
  @Min(1, { message: "Enter the crew's amount for the day." })
  amountPaise: number;
}

export class SaveAttendanceDto {
  @IsMongoId()
  siteId: string;

  @IsDay()
  date: string;

  /** The houses worked on, by booking. They share the day's cost equally. */
  @IsArray()
  @ArrayMinSize(1, { message: 'Select the houses worked on.' })
  @ArrayMaxSize(200)
  @IsMongoId({ each: true })
  bookingIds: string[];

  @IsArray()
  @ArrayMaxSize(500)
  @IsMongoId({ each: true })
  workerIds: string[];

  @IsArray()
  @ArrayMaxSize(50)
  @ValidateNested({ each: true })
  @Type(() => CrewDto)
  crews: CrewDto[];

  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(300)
  note?: string;
}

export class AddLabourPaymentDto {
  @IsIn(LABOUR_KINDS)
  kind: string;

  @IsMongoId()
  targetId: string;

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
