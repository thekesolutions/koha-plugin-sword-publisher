package SWORD::Publisher::Exceptions;

# Copyright 2026 Theke Solutions
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <https://www.gnu.org/licenses/>.

use Modern::Perl;

use Exception::Class (
    'SWORD::Publisher::Exception' => {
        description => 'Something went wrong talking to the SWORD server',
    },
    'SWORD::Publisher::Exception::DepositFailed' => {
        isa         => 'SWORD::Publisher::Exception',
        description => 'The SWORD server rejected the deposit',
        fields      => [ 'status', 'url', 'details' ],
    },
);

=head1 NAME

SWORD::Publisher::Exceptions - Exception classes for the SWORD client

=head1 SYNOPSIS

    SWORD::Publisher::Exception::DepositFailed->throw(
        message => "SWORD deposit failed: HTTP 405 - ...",
        status  => 405,
        url     => $collection_iri,
        details => $details,
    );

=head1 CLASSES

=head2 SWORD::Publisher::Exception

Base class.

=head2 SWORD::Publisher::Exception::DepositFailed

The remote repository could not be reached or did not accept the deposit.
C<status> is the HTTP status code the server answered with (undefined if
the server could not be reached), C<url> the IRI the request was sent to
and C<details> the error extracted from the response.

=cut

1;
