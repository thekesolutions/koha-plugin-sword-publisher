package SWORD::Publisher::Packager::SimpleZip;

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

use parent 'SWORD::Publisher::Packager';

=head1 NAME

SWORD::Publisher::Packager::SimpleZip - SimpleZip packaging

=head2 build_zip

Zips the uploaded files with no additional metadata.

=cut

sub build_zip {
    my ( $self, $files, $atom_entry ) = @_;

    my $zip = Archive::Zip->new;
    for my $upload ( @{$files} ) {
        $zip->addString( $upload->slurp, $upload->filename );
    }

    return $self->_write_zip($zip);
}

1;
