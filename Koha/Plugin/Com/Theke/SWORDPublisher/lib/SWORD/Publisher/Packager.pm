package SWORD::Publisher::Packager;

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

use Archive::Zip qw(:ERROR_CODES :CONSTANTS);
use File::Temp;

use SWORD::Publisher::Packager::SimpleZip;
use SWORD::Publisher::Packager::METSDSpaceSIP;

my %PACKAGERS = (
    'http://purl.org/net/sword/package/SimpleZip'     => 'SWORD::Publisher::Packager::SimpleZip',
    'http://purl.org/net/sword/package/METSDSpaceSIP' => 'SWORD::Publisher::Packager::METSDSpaceSIP',
);

=head1 NAME

SWORD::Publisher::Packager - Base class for SWORDv2 packaging formats

=head2 for_iri

    my $packager = SWORD::Publisher::Packager->for_iri($packaging_iri);

Factory method. Returns the appropriate packager subclass.

=cut

sub for_iri {
    my ( $class, $iri ) = @_;
    my $subclass = $PACKAGERS{$iri} // die "Unsupported packaging format: $iri";
    return $subclass->new;
}

sub new {
    my ($class) = @_;
    return bless {}, $class;
}

=head2 build_zip

    my $zip_content = $packager->build_zip(\@uploads, $atom_entry);

Subclasses must implement this. Returns raw zip bytes.

=cut

sub build_zip {
    die "build_zip must be implemented by subclass";
}

=head2 _write_zip

Helper: writes an Archive::Zip to a tempfile and returns raw bytes.

=cut

sub _write_zip {
    my ( $self, $zip ) = @_;

    my $tmp = File::Temp->new( SUFFIX => '.zip' );
    die "Failed to write zip" unless $zip->writeToFileNamed( $tmp->filename ) == AZ_OK;

    open my $fh, '<:raw', $tmp->filename or die "Cannot read zip: $!";
    local $/;
    return <$fh>;
}

1;
