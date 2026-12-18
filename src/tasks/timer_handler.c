#include "gpio.h"
#include "scheduler.h"
#include "task.h"
#include "timer.h"
#include "timer_frequency.h"

// 4 is used for pwm right now

// Timer 3
void MiscTimerHandler(void)
{
	// I should probably use Tim3 for encoder

	if (!timers[misc_timer]->sr.update_interrupt_pending)
	{
		return;
	}
	timers[misc_timer]->sr.update_interrupt_pending = 0; // clear first

	gpio_write(GPIOA, 5, 1);

	static int16_t			dir		   = 1;
	static volatile int16_t brightness = 0;
	if (brightness == 0)
		dir = 1; // at bottom, go up
	if (brightness == pwm_duty_steps)
		dir = -1; // at top, go down

	brightness += dir;
	set_pwm_duty(pwm_timer, ch1, brightness);
}

void Timer3Handler(void) __attribute__((alias("MiscTimerHandler")));

// ================= The clock stuff
uint32_t clock_long_tick = 0;
// The return value is u32, but it is u16 for certain timers.
uint32_t get_timer_count(enum TIMER_NUMBER timer_number)
{
	return timers[timer_number]->cnt.count32;
}

void ClockTimerHandler(void)
{
	// don't need it, no irq for timer2

	if (!timers[clock_timer]->sr.update_interrupt_pending)
	{
		return;
	}
	timers[clock_timer]->sr.update_interrupt_pending = 0; // clear first

	clock_long_tick++;
}
void Timer2Handler(void) __attribute__((alias("ClockTimerHandler")));

static const float long_timer_duration = (float)((double)clock_frequency / (double)0xFFFF'FFFF);
float			   get_time_s()
{
	struct full_timer a = get_clock_full_timer();
	return (float)a.long_timer * long_timer_duration + (float)a.short_timer / (float)clock_frequency;
}

float get_time_ms()
{
	return ((float)(get_system_short_tick()) / (float)clock_frequency) * 1000;
}
