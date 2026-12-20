import { ChangeDetectionStrategy, Component, inject, OnInit } from '@angular/core';
import { RouterLink } from '@angular/router';
import { BRAND } from '../core/brand';
import { BusinessHoursService } from '../core/business-hours';

@Component({
  selector: 'app-site-footer',
  imports: [RouterLink],
  templateUrl: './site-footer.html',
  styleUrl: './site-footer.css',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class SiteFooter implements OnInit {
  protected readonly brand = BRAND;
  protected readonly hours = inject(BusinessHoursService);
  protected readonly year = new Date().getFullYear();

  ngOnInit(): void {
    void this.hours.load();
  }
}
