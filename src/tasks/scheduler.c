#include "gpio.h"
#include "scheduler.h"
#include "task.h"
#include "timer.h"

uint32_t scheduler_tick = 0;
bool	 first_run		= true;
uint8_t	 task_running[(MAX_TASK + sizeof(uint8_t) - 1) / sizeof(uint8_t)];
bool	 some_task_is_running = false;

bool in_critical_path = false;

task_list_t task_list = {.task_count = 0, .tasks = {0}};
// IMPORTANT: The registers are not saved and restored!
// So, this would cause weird behavior when registers are saved and restored
// It's a c function call. So it knows to save callee saved registers.
// Caller saved registers are saved on the interrupt frame
// Maybe special register would not be saved
void SchedulerTimerHandler(void)
{
	// This is my simple scheduler.
	// Have a list of task. Each task has a function ptr, a frequency, and a priority
	// We also need to have a timer counter.
	// Task are preempted by the scheduler interrupt.
	// But they are not pre

	if (!timers[scheduler_timer]->sr.update_interrupt_pending)
	{
		return;
	}
	timers[scheduler_timer]->sr.update_interrupt_pending = 0; // clear first

#ifdef FALSE_AT_START
	if (scheduler_tick == 0 && first_run)
	{
		first_run = false;
		// for first run or uint32_t overflow.
		for (uint8_t i = 0; i < task_list.task_count; i++)
		{
			task_list.tasks[i].ready = true;
		}
	}
#endif

	scheduler_tick++;
	if (in_critical_path)
	{
		return;
	}

	if (!some_task_is_running)
	{
		for (uint8_t i = 0; i < task_list.task_count; i++)
		{
			task_t	 task = task_list.tasks[i];
			uint32_t diff = scheduler_tick - task.last_run_tick;
			if (diff >= task.frequency_divider || task.ready == true)
			{
				task_list.tasks[i].last_run_tick = scheduler_tick;
				task_list.tasks[i].ready		 = false;
				task_running[i]					 = true;
				some_task_is_running			 = true;
				task.func(); // The tasks are simple. They are the driver.
				// And they put some information available somewhere

				task_running[i]		 = false;
				some_task_is_running = false;
			}
		}
	}
}
void Timer5Handler(void) __attribute__((alias("SchedulerTimerHandler")));
