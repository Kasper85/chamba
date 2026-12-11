import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsNotEmpty, IsOptional, IsString, IsUrl } from 'class-validator';

export class CreatePortfolioItemDto {
  @ApiProperty({ example: 'Instalación de tablero eléctrico trifásico' })
  @IsString()
  @IsNotEmpty()
  title: string;

  @ApiPropertyOptional({ example: 'Cambio de llaves térmicas y ordenamiento de cableado.' })
  @IsString()
  @IsOptional()
  description?: string;

  @ApiProperty({ example: 'https://pub-chamba.r2.dev/portfolio/before-1.jpg' })
  @IsUrl({ require_tld: false })
  beforeImageUrl: string;

  @ApiProperty({ example: 'https://pub-chamba.r2.dev/portfolio/after-1.jpg' })
  @IsUrl({ require_tld: false })
  afterImageUrl: string;

  @ApiPropertyOptional({ example: 'Electricidad' })
  @IsString()
  @IsOptional()
  category?: string;
}
