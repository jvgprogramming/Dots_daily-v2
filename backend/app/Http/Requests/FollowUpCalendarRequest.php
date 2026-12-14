<?php

namespace App\Http\Requests;

use Carbon\CarbonImmutable;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Validator;

/** Date range for the follow-up calendar (one month view, with spill-over days). */
class FollowUpCalendarRequest extends FormRequest
{
    /** A month grid is at most 6 weeks; the cap keeps the query cheap. */
    public const MAX_DAYS = 62;

    public function authorize(): bool
    {
        // Access is enforced by the route's role middleware.
        return true;
    }

    public function rules(): array
    {
        return [
            'from' => ['required', 'date'],
            'to' => ['required', 'date', 'after_or_equal:from'],
        ];
    }

    /** Runs only once the rules above pass, so both dates parse. */
    public function after(): array
    {
        return [
            function (Validator $validator) {
                if ($validator->errors()->isNotEmpty()) {
                    return;
                }
                $span = CarbonImmutable::parse($this->input('from'))->diffInDays(CarbonImmutable::parse($this->input('to')));
                if ($span > self::MAX_DAYS) {
                    $validator->errors()->add('to', 'The calendar range can be at most '.self::MAX_DAYS.' days.');
                }
            },
        ];
    }
}
