<?php

namespace App\Http\Requests;

use Illuminate\Foundation\Http\FormRequest;

/** Voiding a tablet hand-out always needs a reason, for the audit trail. */
class VoidDispensingRequest extends FormRequest
{
    public function authorize(): bool
    {
        // Access is enforced by the route's role middleware.
        return true;
    }

    public function rules(): array
    {
        return [
            'reason' => ['required', 'string', 'min:5', 'max:500'],
        ];
    }

    public function messages(): array
    {
        return [
            'reason.required' => 'Give a reason for voiding this hand-out.',
            'reason.min' => 'The reason must be at least 5 characters.',
        ];
    }
}
