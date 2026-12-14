<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/**
 * A nurse's decision on a proof. Every decision takes an optional note;
 * when one is given for a rejection or a request for new proof, the patient
 * is shown it.
 */
class ReviewVotSubmissionRequest extends FormRequest
{
    public function authorize(): bool
    {
        return $this->user()?->can('review', $this->route('submission')) ?? false;
    }

    public function rules(): array
    {
        // A note is optional for every decision; when given, the patient sees it.
        return [
            'reason' => ['nullable', 'string', 'max:500'],
        ];
    }
}
