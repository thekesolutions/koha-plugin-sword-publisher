#!/usr/bin/env perl

# This file is part of koha-plugin-sword-publisher
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses>.

use Modern::Perl;

use Test::More tests => 3;
use Test::NoWarnings;
use File::Find;

find(
    {
        bydepth  => 1,
        no_chdir => 1,
        wanted   => sub {
            my $m = $_;
            return unless $m =~ s/[.]pm$//;

            # Handle Koha namespace modules (skip lib/ subdirectories
            # that contain their own namespaces like SWORDPublisher::*)
            if ( $m =~ s{^.*/Koha/Plugin/}{Koha/Plugin/} ) {
                return if $m =~ m{/lib/};
                $m =~ s{/}{::}g;
                use_ok($m) || BAIL_OUT("***** PROBLEMS LOADING FILE '$m'");
            }
        },
    },
    '.'
);
